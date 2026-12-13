package dev.gpui.bench;

import android.app.Application;
import dev.gpui.GPUIMessenger;
import java.util.concurrent.CompletableFuture;

public final class BenchApp extends Application {
    @Override public void onCreate() {
        super.onCreate();
        GPUIMessenger bus = GPUIMessenger.shared();
        bus.setBinaryHandler("echo", CompletableFuture::completedFuture);
        bus.setMethodHandler("bench", (method, value) -> {
            if (!method.equals("echo")) throw new GPUIMessenger.ChannelError("not_implemented", method);
            return CompletableFuture.completedFuture(value);
        });
    }
}
