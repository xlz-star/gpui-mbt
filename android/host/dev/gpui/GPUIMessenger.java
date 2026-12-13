package dev.gpui;

import android.os.Handler;
import android.os.Looper;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CompletionException;

/** 进程级消息入口。注册与处理都在主线程，异步回复和事件可以从任意线程提交。 */
public final class GPUIMessenger {
    private static final GPUIMessenger INSTANCE = new GPUIMessenger();
    private static final int BINARY = 0, METHOD = 1, LISTEN = 2, CANCEL = 3, REPLY = 4, FAILURE = 5;
    private static final int SUCCESS = 0, ERROR = 1, EVENT = 2, END = 3, MESSAGE = 4;
    private static native void nativeDeliver(int kind, long id, String name, String message, byte[] payload);

    public interface MethodHandler { CompletableFuture<?> invoke(String method, Object arguments); }
    public interface MessageHandler { CompletableFuture<?> handle(Object arguments); }
    public interface BinaryHandler { CompletableFuture<byte[]> handle(byte[] bytes); }
    public interface EventSink {
        void emit(Object value);
        void end();
        void error(String code, String message);
    }
    /** 返回停止监听的操作。退到后台、取消、结束或出错时在主线程调用一次。 */
    public interface StreamHandler { Runnable listen(Object arguments, EventSink sink); }

    public static final class ChannelError extends RuntimeException {
        public final String code;
        public ChannelError(String code, String message) {
            super(message);
            this.code = code;
        }
    }

    private final Handler main = new Handler(Looper.getMainLooper());
    private final Map<String, MethodHandler> methods = new HashMap<>();
    private final Map<String, BinaryHandler> messages = new HashMap<>();
    private final Map<String, StreamHandler> sources = new HashMap<>();
    private final Map<Long, Request> requests = new HashMap<>();
    private boolean started, active;
    private byte[] response;
    private ChannelError failure;

    private GPUIMessenger() {}
    public static GPUIMessenger shared() { return INSTANCE; }
    void started() { started = true; }

    private static <T> void register(Map<String, T> handlers, String name, T handler) {
        if (Looper.myLooper() != Looper.getMainLooper()) throw new IllegalStateException("Expected main thread");
        if (handler == null) handlers.remove(name);
        else handlers.put(name, handler);
    }

    public void setMethodHandler(String name, MethodHandler handler) { register(methods, name, handler); }
    public void setStreamHandler(String name, StreamHandler handler) { register(sources, name, handler); }
    public void setBinaryHandler(String name, BinaryHandler handler) { register(messages, name, handler); }
    public void setMessageHandler(String name, MessageHandler handler) {
        setBinaryHandler(name, handler == null ? null : bytes ->
                handler.handle(GPUICodec.decode(bytes)).thenApply(GPUICodec::encode));
    }

    /** 原生主动发给 MoonBit。消息在主线程的下一轮调度中同步处理，不重入正在更新的实体。 */
    public CompletableFuture<byte[]> sendBinary(String name, byte[] payload) {
        CompletableFuture<byte[]> result = new CompletableFuture<>();
        main.post(() -> {
            if (result.isCancelled()) return;
            if (!started) {
                result.completeExceptionally(new ChannelError("unavailable", name));
                return;
            }
            // 原生处理器可在完成回调里继续发消息，必须等 MoonBit 返回再完成 future。
            try {
                nativeDeliver(MESSAGE, 0, name, "", payload);
                if (failure != null) result.completeExceptionally(failure);
                else if (response != null) result.complete(response);
                else result.completeExceptionally(new ChannelError("missing_reply", name));
            } finally {
                response = null;
                failure = null;
            }
        });
        return result;
    }

    public CompletableFuture<Object> send(String name, Object value) {
        return sendBinary(name, GPUICodec.encode(value)).thenApply(GPUICodec::decode);
    }

    // 从 JNI 进入。回复由 MoonBit 同步给出，用户的 continuation 在退出 MoonBit 后才执行。
    private void receive(int kind, long id, String name, String method, byte[] data) {
        if (kind == REPLY || kind == FAILURE) {
            if (kind == REPLY) response = data;
            else failure = new ChannelError(name, method);
            return;
        }
        if (kind == CANCEL) {
            Request previous = requests.remove(id);
            if (previous != null && previous.cleanup != null) main.post(previous::stop);
            return;
        }
        Request task = new Request(kind, id, name, method, data);
        requests.put(id, task);
        if (kind != LISTEN || active) main.post(task);
    }

    void setActive(boolean enabled) {
        if (active == enabled) return;
        active = enabled;
        if (requests.isEmpty()) return;
        for (Request task : new ArrayList<>(requests.values())) {
            if (task.kind != LISTEN) continue;
            if (active) main.post(task);
            else {
                // 恢复时仍沿用订阅编号，旧生产者排队中的事件不能交给新订阅。
                requests.put(task.id, new Request(LISTEN, task.id, task.name, task.method, task.data));
                task.stop();
            }
        }
    }

    private final class Request implements Runnable, EventSink {
        final int kind;
        final long id;
        final String name, method;
        final byte[] data;
        Runnable cleanup;

        Request(int kind, long id, String name, String method, byte[] data) {
            this.kind = kind;
            this.id = id;
            this.name = name;
            this.method = method;
            this.data = data;
        }

        boolean current() { return requests.get(id) == this; }
        void stop() {
            if (cleanup != null) {
                Runnable action = cleanup;
                cleanup = null;
                action.run();
            }
        }

        @Override public void run() {
            if (!current()) return;
            try {
                CompletableFuture<?> future;
                if (kind == LISTEN) {
                    StreamHandler source = sources.get(name);
                    if (source == null) throw new ChannelError("not_implemented", name);
                    cleanup = source.listen(GPUICodec.decode(data), this);
                    return;
                } else if (kind == METHOD) {
                    MethodHandler handler = methods.get(name);
                    if (handler == null) throw new ChannelError("not_implemented", name);
                    future = handler.invoke(method, GPUICodec.decode(data));
                } else {
                    BinaryHandler handler = messages.get(name);
                    if (handler == null) throw new ChannelError("not_implemented", name);
                    future = handler.handle(data);
                }
                cleanup = () -> future.cancel(false);
                future.whenComplete((value, error) -> main.post(() -> {
                    if (!current()) return;
                    if (error != null) fail(error);
                    else publish(SUCCESS, value);
                }));
            } catch (RuntimeException error) {
                fail(error);
            }
        }

        void publish(int delivery, Object value) {
            if (!current()) return;
            byte[] output;
            try {
                output = kind == BINARY ? (byte[])value : GPUICodec.encode(value);
                if (output == null) throw new GPUICodec.Invalid("Expected byte[]");
            } catch (GPUICodec.Invalid error) {
                fail(error);
                return;
            }
            if (delivery == EVENT) nativeDeliver(EVENT, id, "", "", output);
            else finish(SUCCESS, "", "", output);
        }

        void fail(Throwable error) {
            if (error instanceof CompletionException && error.getCause() != null) error = error.getCause();
            String code = error instanceof ChannelError e ? e.code
                    : error instanceof GPUICodec.Invalid ? "invalid_message" : "native_error";
            finish(ERROR, code, error.getMessage(), null);
        }

        void finish(int delivery, String code, String message, byte[] output) {
            if (!requests.remove(id, this)) return;
            if (kind == LISTEN) stop();
            nativeDeliver(delivery, id, code, message, output);
        }

        @Override public void emit(Object value) { main.post(() -> publish(EVENT, value)); }
        @Override public void end() { main.post(() -> finish(END, "", "", null)); }
        @Override public void error(String code, String message) {
            main.post(() -> finish(ERROR, code, message, null));
        }
    }
}
