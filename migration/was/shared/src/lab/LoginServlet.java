package lab;

import java.io.IOException;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.Arrays;
import javax.servlet.ServletException;
import javax.servlet.annotation.WebServlet;
import javax.servlet.http.HttpServlet;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpServletResponse;
import javax.servlet.http.HttpSession;

@WebServlet(urlPatterns = {"/login", "/logout"}, loadOnStartup = 1)
public final class LoginServlet extends HttpServlet {
    private static final long serialVersionUID = 1L;
    private static final int SESSION_IDLE_SECONDS = 15 * 60;
    private String dummyHash;

    @Override
    public void init() throws ServletException {
        char[] dummy = "diaglab-password-timing-check".toCharArray();
        try {
            dummyHash = PasswordHasher.hash(dummy);
        } catch (RuntimeException exception) {
            throw new ServletException("Password hashing unavailable", exception);
        } finally {
            Arrays.fill(dummy, '\0');
        }
    }

    @Override
    protected void doGet(HttpServletRequest request, HttpServletResponse response)
            throws IOException {
        prepare(response);
        if ("/logout".equals(request.getServletPath())) {
            response.setHeader("Allow", "POST");
            reply(response, 405, "USE_POST");
            return;
        }
        HttpSession session = request.getSession(false);
        if (session == null
                || !Boolean.TRUE.equals(session.getAttribute("db_authenticated"))
                || !(session.getAttribute("user_id") instanceof Integer)
                || !validRole((String) session.getAttribute("role"))) {
            reply(response, 401, "LOGIN_REQUIRED");
            return;
        }
        reply(response, 200, "SESSION_OK\nuser_id=" + session.getAttribute("user_id")
                + "\nuser=" + session.getAttribute("user")
                + "\nrole=" + session.getAttribute("role"));
    }

    @Override
    protected void doPost(HttpServletRequest request, HttpServletResponse response)
            throws IOException {
        prepare(response);
        if ("/logout".equals(request.getServletPath())) {
            HttpSession session = request.getSession(false);
            if (session != null) {
                session.invalidate();
            }
            reply(response, 200, "LOGOUT_OK");
            return;
        }

        request.setCharacterEncoding("UTF-8");
        String username = request.getParameter("username");
        String supplied = request.getParameter("password");
        if (username == null || username.isBlank() || username.length() > 50
                || supplied == null || supplied.isEmpty() || supplied.length() > 256) {
            reply(response, 401, "LOGIN_FAILED");
            return;
        }

        AuthUser user;
        try {
            user = find(username);
        } catch (SQLException exception) {
            getServletContext().log("DB login unavailable: SQLState=" + exception.getSQLState()
                    + ", errorCode=" + exception.getErrorCode());
            reply(response, 503, "DATABASE_UNAVAILABLE");
            return;
        } catch (IOException exception) {
            getServletContext().log("DB login unavailable: configuration cannot be read");
            reply(response, 503, "DATABASE_UNAVAILABLE");
            return;
        }

        char[] password = supplied.toCharArray();
        try {
            boolean supported = user != null && PasswordHasher.isSupportedHash(user.hash());
            boolean verified = PasswordHasher.verify(password, supported ? user.hash() : dummyHash);
            if (!supported || !verified || !validRole(user.role())) {
                reply(response, 401, "LOGIN_FAILED");
                return;
            }

            HttpSession oldSession = request.getSession(false);
            if (oldSession != null) {
                oldSession.invalidate();
            }
            HttpSession session = request.getSession(true);
            session.setMaxInactiveInterval(SESSION_IDLE_SECONDS);
            session.setAttribute("user_id", user.id());
            session.setAttribute("user", user.username());
            session.setAttribute("role", user.role());
            session.setAttribute("db_authenticated", Boolean.TRUE);
            reply(response, 200, "LOGIN_OK\nuser_id=" + user.id()
                    + "\nuser=" + user.username() + "\nrole=" + user.role());
        } finally {
            Arrays.fill(password, '\0');
        }
    }

    private AuthUser find(String username) throws IOException, SQLException {
        try (Connection connection = Db.open();
             PreparedStatement statement = connection.prepareStatement(
                     "SELECT user_id, username, password, role FROM users WHERE username = ? LIMIT 1")) {
            statement.setString(1, username);
            try (ResultSet result = statement.executeQuery()) {
                if (!result.next()) {
                    return null;
                }
                return new AuthUser(result.getInt("user_id"), result.getString("username"),
                        result.getString("password"), result.getString("role"));
            }
        }
    }

    private static boolean validRole(String role) {
        return "PARTNER".equals(role) || "ADMIN".equals(role);
    }

    private static void prepare(HttpServletResponse response) {
        response.setContentType("text/plain;charset=UTF-8");
        response.setHeader("Cache-Control", "no-store");
        response.setHeader("X-Content-Type-Options", "nosniff");
    }

    private static void reply(HttpServletResponse response, int status, String body)
            throws IOException {
        response.setStatus(status);
        response.getWriter().println(body);
    }

    private record AuthUser(int id, String username, String hash, String role) {
    }
}
