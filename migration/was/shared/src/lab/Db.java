package lab;

import java.io.IOException;
import java.io.Reader;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.SQLException;
import java.util.Properties;
import java.util.Set;

public final class Db {
    private static final Path SETTINGS = Path.of("/etc/tomcat/diaglab-db.properties");

    private Db() {
    }

    public static Connection open() throws IOException, SQLException {
        Properties settings = load();
        return connect(settings.getProperty("url"), settings.getProperty("user"),
                settings.getProperty("password"));
    }

    static Connection openAs(String username, char[] password) throws IOException, SQLException {
        Properties settings = load();
        return connect(settings.getProperty("url"), username, new String(password));
    }

    private static Properties load() throws IOException {
        Properties settings = new Properties();
        try (Reader reader = Files.newBufferedReader(SETTINGS, StandardCharsets.UTF_8)) {
            settings.load(reader);
        }
        String url = settings.getProperty("url", "");
        int separator = url.indexOf('?');
        int sslModeCount = 0;
        boolean requiresTls = false;
        if (separator >= 0) {
            for (String parameter : url.substring(separator + 1).split("&")) {
                String[] parts = parameter.split("=", 2);
                String key = URLDecoder.decode(parts[0], StandardCharsets.UTF_8);
                if ("sslMode".equalsIgnoreCase(key)) {
                    sslModeCount++;
                    requiresTls = "sslMode".equals(parts[0]) && parts.length == 2
                            && Set.of("REQUIRED", "VERIFY_CA", "VERIFY_IDENTITY").contains(parts[1]);
                }
            }
        }
        if (!url.startsWith("jdbc:mysql://") || sslModeCount != 1 || !requiresTls) {
            throw new IOException("JDBC URL must explicitly require TLS");
        }
        return settings;
    }

    private static Connection connect(String url, String username, String password)
            throws SQLException {
        if (username == null || username.isBlank() || password == null || password.isEmpty()) {
            throw new SQLException("DB credentials are missing", "08001");
        }
        try {
            Class.forName("com.mysql.cj.jdbc.Driver");
        } catch (ClassNotFoundException exception) {
            throw new SQLException("Connector/J is unavailable", "08001");
        }
        return DriverManager.getConnection(url, username, password);
    }
}
