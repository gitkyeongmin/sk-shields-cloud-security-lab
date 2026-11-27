package lab;

import java.io.Console;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

public final class PasswordMigration {
    private static final int MAX_USERS = 1000;

    private PasswordMigration() {
    }

    public static void main(String[] args) {
        boolean apply = args.length == 2 && "--apply".equals(args[0]);
        boolean check = args.length == 1 && "--check".equals(args[0]);
        if (!apply && !check) {
            System.err.println("Usage: lab.PasswordMigration --check | --apply EXPECTED_USERS");
            System.exit(2);
            return;
        }
        int expected = -1;
        if (apply) {
            try {
                expected = Integer.parseInt(args[1]);
                if (expected < 1 || expected > MAX_USERS) {
                    throw new NumberFormatException();
                }
            } catch (NumberFormatException exception) {
                System.err.println("EXPECTED_USERS must be between 1 and " + MAX_USERS);
                System.exit(2);
                return;
            }
        }

        Console console = System.console();
        if (console == null) {
            System.err.println("Run directly in a terminal; do not pipe the password");
            System.exit(2);
            return;
        }
        char[] password = console.readPassword("Temporary DB account diaglab_migrate password: ");
        if (password == null || password.length == 0) {
            System.err.println("A temporary DB account password is required");
            System.exit(2);
            return;
        }
        int exitCode = 0;
        try (Connection connection = Db.openAs("diaglab_migrate", password)) {
            migrate(connection, apply, expected);
        } catch (Exception exception) {
            System.err.println("MIGRATION_FAILED type=" + exception.getClass().getSimpleName());
            if (exception instanceof SQLException sql) {
                System.err.println("SQLState=" + sql.getSQLState() + ", errorCode=" + sql.getErrorCode());
            } else if (exception instanceof IllegalStateException) {
                System.err.println(exception.getMessage());
            }
            exitCode = 1;
        } finally {
            Arrays.fill(password, '\0');
        }
        if (exitCode != 0) {
            System.exit(exitCode);
        }
    }

    private static void migrate(Connection connection, boolean apply, int expected) throws Exception {
        List<Row> rows = new ArrayList<>();
        if (apply) {
            connection.setAutoCommit(false);
        } else {
            connection.setReadOnly(true);
        }
        try {
            try (PreparedStatement statement = connection.prepareStatement(
                    "SELECT user_id, password FROM users ORDER BY user_id" + (apply ? " FOR UPDATE" : ""));
                 ResultSet result = statement.executeQuery()) {
                while (result.next()) {
                    if (rows.size() == MAX_USERS) {
                        throw new IllegalStateException("Too many users for this lab migration");
                    }
                    String stored = result.getString("password");
                    boolean hashed = PasswordHasher.isSupportedHash(stored);
                    int userId = result.getInt("user_id");
                    if (stored == null || stored.isEmpty() || (!hashed && looksLikeHash(stored))) {
                        throw new IllegalStateException("Password format needs review; user_id=" + userId);
                    }
                    rows.add(new Row(userId, stored.toCharArray(), hashed));
                }
            }
            if (rows.isEmpty()) {
                throw new IllegalStateException("No users found; nothing changed");
            }
            long alreadyHashed = rows.stream().filter(Row::hashed).count();
            System.out.println("users_total=" + rows.size());
            System.out.println("plaintext_to_convert=" + (rows.size() - alreadyHashed));
            System.out.println("already_hashed=" + alreadyHashed);
            if (!apply) {
                System.out.println("MIGRATION_CHECK_OK (no data changed)");
                return;
            }
            if (rows.size() != expected) {
                throw new IllegalStateException("User count changed; run --check again before applying");
            }
            int updated = 0;
            try (PreparedStatement update = connection.prepareStatement(
                    "UPDATE users SET password = ? WHERE user_id = ? "
                    + "AND CAST(password AS BINARY) = CAST(? AS BINARY)")) {
                for (Row row : rows) {
                    if (row.hashed()) {
                        continue;
                    }
                    String hash = PasswordHasher.hash(row.password());
                    if (!PasswordHasher.verify(row.password(), hash) || hash.length() > 255) {
                        throw new IllegalStateException("Hash verification failed; user_id=" + row.id());
                    }
                    update.setString(1, hash);
                    update.setInt(2, row.id());
                    update.setString(3, new String(row.password()));
                    if (update.executeUpdate() != 1) {
                        throw new IllegalStateException("Row update failed; user_id=" + row.id());
                    }
                    updated++;
                }
            }
            connection.commit();
            System.out.println("MIGRATION_OK updated=" + updated + ", skipped=" + alreadyHashed);
        } catch (Exception exception) {
            if (apply) {
                try {
                    connection.rollback();
                } catch (SQLException rollbackFailure) {
                    exception.addSuppressed(rollbackFailure);
                }
            }
            throw exception;
        } finally {
            for (Row row : rows) {
                Arrays.fill(row.password(), '\0');
            }
        }
    }

    private static boolean looksLikeHash(String value) {
        return value.startsWith("$") || value.startsWith("{SHA")
                || value.startsWith("{SSHA") || value.startsWith("pbkdf2")
                || value.startsWith("argon2") || value.startsWith("scrypt")
                || value.matches("(?i)[0-9a-f]{32}|[0-9a-f]{40}|[0-9a-f]{64}|[0-9a-f]{128}");
    }

    private record Row(int id, char[] password, boolean hashed) {
    }
}
