package lab;

import java.io.IOException;
import java.sql.Connection;
import java.sql.SQLException;
import javax.servlet.annotation.WebServlet;
import javax.servlet.http.HttpServlet;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpServletResponse;
import javax.servlet.http.HttpSession;

@WebServlet("/internal/project")
public final class InternalProjectServlet extends HttpServlet {
    private static final long serialVersionUID = 1L;

    @Override
    protected void doGet(HttpServletRequest request, HttpServletResponse response)
            throws IOException {
        response.setContentType("text/plain;charset=UTF-8");
        response.setHeader("Cache-Control", "no-store");
        response.setHeader("X-Content-Type-Options", "nosniff");

        String address = request.getRemoteAddr();
        if (!"127.0.0.1".equals(address) && !"::1".equals(address)
                && !"0:0:0:0:0:0:0:1".equals(address)) {
            reply(response, HttpServletResponse.SC_FORBIDDEN, "INTERNAL_ONLY");
            return;
        }

        int userId = authenticatedUserId(request);
        if (userId == 0) {
            reply(response, HttpServletResponse.SC_UNAUTHORIZED, "LOGIN_REQUIRED");
            return;
        }

        int projectId = readProjectId(request);
        if (projectId == 0) {
            reply(response, HttpServletResponse.SC_BAD_REQUEST, "INVALID_PROJECT_ID");
            return;
        }

        Project project;
        try {
            project = findAssignedProject(projectId, userId);
        } catch (SQLException | IOException failure) {
            getServletContext().log("Internal project lookup unavailable: "
                    + failure.getClass().getSimpleName());
            reply(response, HttpServletResponse.SC_SERVICE_UNAVAILABLE, "LOOKUP_UNAVAILABLE");
            return;
        }

        if (project == null) {
            reply(response, HttpServletResponse.SC_FORBIDDEN, "PROJECT_FORBIDDEN");
            return;
        }

        reply(response, HttpServletResponse.SC_OK, "PROJECT_OK\n"
                + "project_id=" + projectId + "\n"
                + "project_code=" + project.code() + "\n"
                + "project_name=" + project.name());
    }

    private static Project findAssignedProject(int projectId, int userId)
            throws SQLException, IOException {
        String sql = """
                SELECT project_code, project_name
                FROM projects
                WHERE project_id = ? AND user_id = ?
                """;
        try (Connection connection = Db.open();
                var query = connection.prepareStatement(sql)) {
            query.setInt(1, projectId);
            query.setInt(2, userId);
            try (var rows = query.executeQuery()) {
                if (rows.next()) {
                    return new Project(rows.getString(1), rows.getString(2));
                }
                return null;
            }
        }
    }

    private static int authenticatedUserId(HttpServletRequest request) {
        HttpSession session = request.getSession(false);
        if (session == null) {
            return 0;
        }

        try {
            Object id = session.getAttribute("user_id");
            Object role = session.getAttribute("role");
            if (Boolean.TRUE.equals(session.getAttribute("db_authenticated"))
                    && ("PARTNER".equals(role) || "ADMIN".equals(role))
                    && id instanceof Integer userId && userId > 0) {
                return userId;
            }
        } catch (IllegalStateException expiredSession) {
            return 0;
        }
        return 0;
    }

    private static int readProjectId(HttpServletRequest request) {
        String[] values = request.getParameterValues("project_id");
        if (values == null || values.length != 1 || values[0] == null
                || !values[0].matches("[1-9][0-9]{0,9}")) {
            return 0;
        }
        try {
            return Integer.parseInt(values[0]);
        } catch (NumberFormatException outOfRange) {
            return 0;
        }
    }

    private static void reply(HttpServletResponse response, int status, String body)
            throws IOException {
        response.setStatus(status);
        response.getWriter().println(body);
    }

    private record Project(String code, String name) {}
}
