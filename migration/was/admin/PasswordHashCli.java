package lab;

import java.io.Console;
import java.util.Arrays;

public final class PasswordHashCli {
    private PasswordHashCli() {
    }

    public static void main(String[] args) {
        Console console = System.console();
        if (console == null) {
            throw new IllegalStateException("Run directly in an interactive terminal");
        }
        char[] password = console.readPassword("New password: ");
        char[] confirmation = null;
        try {
            if (password == null || password.length == 0 || password.length > 256) {
                throw new IllegalArgumentException("Password must contain 1 to 256 characters");
            }
            confirmation = console.readPassword("Repeat new password: ");
            if (confirmation == null || !Arrays.equals(password, confirmation)) {
                throw new IllegalArgumentException("Passwords do not match");
            }
            String hash = PasswordHasher.hash(password);
            if (!PasswordHasher.verify(password, hash)) {
                throw new IllegalStateException("Generated hash verification failed");
            }
            console.printf("NEW_PASSWORD_HASH%n%s%n", hash);
        } finally {
            if (password != null) {
                Arrays.fill(password, '\0');
            }
            if (confirmation != null) {
                Arrays.fill(confirmation, '\0');
            }
        }
    }
}
