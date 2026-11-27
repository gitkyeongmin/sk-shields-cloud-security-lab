package lab;

import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.util.Arrays;
import java.util.Base64;
import javax.crypto.SecretKeyFactory;
import javax.crypto.spec.PBEKeySpec;

public final class PasswordHasher {
    public static final int DEFAULT_ITERATIONS = 600_000;

    private static final String SCHEME = "pbkdf2_sha256";
    private static final int SALT_BYTES = 16;
    private static final int KEY_BYTES = 32;
    private static final int ENCODED_LENGTH = 90;
    private static final SecureRandom RANDOM = new SecureRandom();
    private static final Base64.Encoder ENCODER = Base64.getEncoder();
    private static final Base64.Decoder DECODER = Base64.getDecoder();

    private PasswordHasher() {
    }

    // The caller owns, and should clear, the supplied password array.
    public static String hash(char[] password) {
        if (password == null) {
            throw new IllegalArgumentException("Password must not be null");
        }
        byte[] salt = new byte[SALT_BYTES];
        byte[] key = null;
        RANDOM.nextBytes(salt);
        try {
            key = derive(password, salt);
            return SCHEME + "$" + DEFAULT_ITERATIONS + "$"
                    + ENCODER.encodeToString(salt) + "$" + ENCODER.encodeToString(key);
        } finally {
            clear(salt);
            clear(key);
        }
    }

    public static boolean verify(char[] password, String encodedHash) {
        if (password == null) {
            return false;
        }
        ParsedHash parsed = parse(encodedHash);
        if (parsed == null) {
            return false;
        }
        byte[] actual = null;
        try {
            actual = derive(password, parsed.salt());
            return MessageDigest.isEqual(parsed.key(), actual);
        } finally {
            clear(actual);
            parsed.clear();
        }
    }

    public static boolean isSupportedHash(String encodedHash) {
        ParsedHash parsed = parse(encodedHash);
        if (parsed == null) {
            return false;
        }
        parsed.clear();
        return true;
    }

    private static byte[] derive(char[] password, byte[] salt) {
        PBEKeySpec specification = new PBEKeySpec(
                password, salt, DEFAULT_ITERATIONS, KEY_BYTES * 8);
        try {
            return SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
                    .generateSecret(specification).getEncoded();
        } catch (GeneralSecurityException exception) {
            throw new IllegalStateException("PBKDF2WithHmacSHA256 is unavailable", exception);
        } finally {
            specification.clearPassword();
        }
    }

    private static ParsedHash parse(String encodedHash) {
        if (encodedHash == null || encodedHash.length() != ENCODED_LENGTH) {
            return null;
        }
        String[] fields = encodedHash.split("\\$", -1);
        if (fields.length != 4 || !SCHEME.equals(fields[0])
                || !Integer.toString(DEFAULT_ITERATIONS).equals(fields[1])
                || fields[2].length() != 24 || fields[3].length() != 44) {
            return null;
        }
        byte[] salt = null;
        byte[] key = null;
        try {
            salt = DECODER.decode(fields[2]);
            key = DECODER.decode(fields[3]);
            if (salt.length != SALT_BYTES || key.length != KEY_BYTES
                    || !ENCODER.encodeToString(salt).equals(fields[2])
                    || !ENCODER.encodeToString(key).equals(fields[3])) {
                clear(salt);
                clear(key);
                return null;
            }
            return new ParsedHash(salt, key);
        } catch (IllegalArgumentException exception) {
            clear(salt);
            clear(key);
            return null;
        }
    }

    private static void clear(byte[] bytes) {
        if (bytes != null) {
            Arrays.fill(bytes, (byte) 0);
        }
    }

    private record ParsedHash(byte[] salt, byte[] key) {
        void clear() {
            PasswordHasher.clear(salt);
            PasswordHasher.clear(key);
        }
    }
}
