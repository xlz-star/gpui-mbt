package dev.gpui;

import java.io.ByteArrayOutputStream;
import java.nio.BufferUnderflowException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.CharBuffer;
import java.nio.charset.CharacterCodingException;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** 与 channel/codec.mbt 共用的格式。字符串严格使用 UTF-8，整数和浮点数为小端 64 位。 */
final class GPUICodec {
    private static final int MAX_DEPTH = 128;

    static final class Invalid extends IllegalArgumentException {
        Invalid(String reason) { super(reason); }
    }

    static byte[] encode(Object value) {
        Writer out = new Writer();
        out.value(value, 0);
        return out.toByteArray();
    }

    private static final class Writer extends ByteArrayOutputStream {
        void length(int n) {
            while (n >= 128) {
                write(n | 128);
                n >>>= 7;
            }
            write(n);
        }

        void number(long bits) {
            for (int i = 0; i < 8; i++) {
                write((int)bits);
                bits >>>= 8;
            }
        }

        void string(String text) {
            try {
                ByteBuffer utf8 = StandardCharsets.UTF_8.newEncoder().encode(CharBuffer.wrap(text));
                length(utf8.remaining());
                write(utf8.array(), utf8.arrayOffset() + utf8.position(), utf8.remaining());
            } catch (CharacterCodingException e) {
                throw new Invalid("Unpaired UTF-16 surrogate");
            }
        }

        void value(Object v, int depth) {
            if (v == null) write(0);
            else if (v instanceof Boolean b) write(b ? 2 : 1);
            else if (v instanceof Long || v instanceof Integer || v instanceof Short || v instanceof Byte) {
                write(3);
                number(((Number)v).longValue());
            } else if (v instanceof Double || v instanceof Float) {
                write(4);
                number(Double.doubleToRawLongBits(((Number)v).doubleValue()));
            } else if (v instanceof String text) {
                write(5);
                string(text);
            } else if (v instanceof byte[] data) {
                write(6);
                length(data.length);
                write(data, 0, data.length);
            } else if (depth >= MAX_DEPTH) throw new Invalid("Too deeply nested");
            else if (v instanceof List<?> list) {
                write(7);
                length(list.size());
                for (Object item : list) value(item, depth + 1);
            } else if (v instanceof Map<?, ?> map) {
                write(8);
                length(map.size());
                for (Map.Entry<?, ?> entry : map.entrySet()) {
                    if (!(entry.getKey() instanceof String key)) throw new Invalid("Expected a string key");
                    string(key);
                    value(entry.getValue(), depth + 1);
                }
            } else throw new Invalid("Unsupported type " + v.getClass().getName());
        }
    }

    static Object decode(byte[] bytes) {
        ByteBuffer data = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN);
        try {
            Object result = read(data, 0);
            if (data.hasRemaining()) throw new Invalid("Trailing bytes");
            return result;
        } catch (BufferUnderflowException e) {
            throw new Invalid("Truncated value");
        }
    }

    // 每字节串、每个列表元素至少占一个字节，每对键值至少两个。先检查余量再分配。
    private static int length(ByteBuffer data, int unit) {
        int result = 0;
        for (int shift = 0; shift <= 28; shift += 7) {
            int b = data.get() & 255;
            if (shift == 28 && b > 7) break;
            result |= (b & 127) << shift;
            if (b < 128) {
                if (b == 0 && shift > 0) break;
                if (result > data.remaining() / unit) break;
                return result;
            }
        }
        throw new Invalid("Invalid length");
    }

    private static String string(ByteBuffer data) {
        int n = length(data, 1);
        ByteBuffer bytes = data.slice();
        bytes.limit(n);
        data.position(data.position() + n);
        try {
            return StandardCharsets.UTF_8.newDecoder().decode(bytes).toString();
        } catch (CharacterCodingException e) {
            throw new Invalid("Malformed UTF-8");
        }
    }

    private static Object read(ByteBuffer data, int depth) {
        int tag = data.get() & 255;
        if ((tag == 7 || tag == 8) && depth >= MAX_DEPTH) throw new Invalid("Too deeply nested");
        return switch (tag) {
            case 0 -> null;
            case 1 -> false;
            case 2 -> true;
            case 3 -> data.getLong();
            case 4 -> data.getDouble();
            case 5 -> string(data);
            case 6 -> {
                byte[] bytes = new byte[length(data, 1)];
                data.get(bytes);
                yield bytes;
            }
            case 7 -> {
                int count = length(data, 1);
                ArrayList<Object> list = new ArrayList<>(count);
                for (int i = 0; i < count; i++) list.add(read(data, depth + 1));
                yield list;
            }
            case 8 -> {
                int count = length(data, 2);
                Map<String, Object> map = new LinkedHashMap<>(count);
                for (int i = 0; i < count; i++) {
                    String key = string(data);
                    if (map.containsKey(key)) throw new Invalid("Duplicate key");
                    map.put(key, read(data, depth + 1));
                }
                yield map;
            }
            default -> throw new Invalid("Unknown tag " + tag);
        };
    }
}
