package lab;

import java.io.IOException;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import javax.servlet.annotation.WebServlet;
import javax.servlet.http.HttpServlet;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpServletResponse;

/**
 * LAB-ONLY INTENTIONALLY VULNERABLE VARIANT (the "8081" vulnerable environment).
 *
 * <p>This is the deliberately weakened counterpart of the patched
 * {@code a01-upload/src/lab/InternalProjectServlet.java}. It exists only to
 * demonstrate the XXE -> SSRF -> Broken Access Control (A01) chain for the
 * Before/After secure-coding report inside the isolated lab. Do NOT deploy it
 * anywhere real.
 *
 * <p>Differences from the patched version:
 * <ul>
 *   <li>Session authentication is removed (no {@code authenticatedUserId} / 401),
 *       so a session-less request (such as the one the XML parser issues during an
 *       XXE/SSRF) is served. This is CWE-862 Missing Authorization.</li>
 *   <li>The ownership condition is removed from the lookup
 *       ({@code WHERE project_id = ?} instead of
 *       {@code WHERE project_id = ? AND user_id = ?}), so any caller can read any
 *       project. This is CWE-639 Authorization Bypass Through User-Controlled Key.</li>
 * </ul>
 *
 * <p>Kept from the patched version: the loopback IP gate (so the endpoint is only
 * reachable from the WAS itself, which is exactly why an SSRF is required to reach
 * it) and PreparedStatement binding (so this is an authorization flaw, not SQLi).
 */
@WebServlet("/internal/project")
public final class InternalProjectServlet extends HttpServlet {
    private static final long serialVersionUID = 1L;

    @Override
    protected void doGet(HttpServletRequest request, HttpServletResponse response)
            throws IOException {
        response.setContentType("text/plain;charset=UTF-8");
        response.setHeader("Cache-Control", "no-store");
        response.setHeader("X-Content-Type-Options", "nosniff");

        // KEPT: loopback-only gate. External callers are blocked (403), which is
        // what forces an attacker to pivot through the WAS via XXE/SSRF.
        String address = request.getRemoteAddr();
        if (!"127.0.0.1".equals(address) && !"::1".equals(address)
                && !"0:0:0:0:0:0:0:1".equals(address)) {
            reply(response, HttpServletResponse.SC_FORBIDDEN, "INTERNAL_ONLY");
            return;
        }

        // VULN: no session / role / ownership check for loopback callers.
        int projectId = readProjectId(request);
        if (projectId == 0) {
            reply(response, HttpServletResponse.SC_BAD_REQUEST, "INVALID_PROJECT_ID");
            return;
        }

        Project project;
        try {
            project = findProject(projectId);
        } catch (SQLException | IOException failure) {
            getServletContext().log("Internal project lookup unavailable: "
                    + failure.getClass().getSimpleName());
            reply(response, HttpServletResponse.SC_SERVICE_UNAVAILABLE, "LOOKUP_UNAVAILABLE");
            return;
        }

        if (project == null) {
            reply(response, HttpServletResponse.SC_NOT_FOUND, "PROJECT_NOT_FOUND");
            return;
        }

        // XML-safe plaintext (no '<', '&', ']]>') so the value substitutes cleanly
        // into the &xxe; general-entity reference inside <content> when the
        // vulnerable upload/preview parser expands it.
        reply(response, HttpServletResponse.SC_OK, "PROJECT_OK\n"
                + "project_id=" + projectId + "\n"
                + "project_code=" + project.code() + "\n"
                + "project_name=" + project.name());
    }

    // VULN: ownership condition removed; any existing project_id is returned.
    private static Project findProject(int projectId) throws SQLException, IOException {
        String sql = "SELECT project_code, project_name FROM projects WHERE project_id = ?";
        try (Connection connection = Db.open();
                PreparedStatement query = connection.prepareStatement(sql)) {
            query.setInt(1, projectId);
            try (ResultSet rows = query.executeQuery()) {
                if (rows.next()) {
                    return new Project(rows.getString(1), rows.getString(2));
                }
                return null;
            }
        }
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
