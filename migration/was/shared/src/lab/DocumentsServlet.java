package lab;

import java.io.IOException;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.Map;
import javax.servlet.annotation.WebServlet;
import javax.servlet.http.HttpServlet;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpServletResponse;
import javax.servlet.http.HttpSession;

@WebServlet("/documents")
public final class DocumentsServlet extends HttpServlet {
    private static final long serialVersionUID = 1L;
    private static final int PAGE_SIZE = 50;

    @Override
    protected void doGet(HttpServletRequest request, HttpServletResponse response)
            throws IOException {
        prepare(response);
        int userId = sessionUserId(request);
        if (userId == 0) {
            error(response, 401, "LOGIN_REQUIRED");
            return;
        }
        Integer before = null;
        Map<String, String[]> parameters = request.getParameterMap();
        if (!parameters.isEmpty()) {
            String[] values = parameters.get("before");
            if (parameters.size() != 1 || values == null || values.length != 1
                    || values[0] == null || !values[0].matches("[1-9][0-9]{0,9}")) {
                error(response, 400, "INVALID_QUERY");
                return;
            }
            try {
                before = Integer.valueOf(values[0]);
            } catch (NumberFormatException exception) {
                error(response, 400, "INVALID_QUERY");
                return;
            }
        }

        String body;
        try (Connection connection = Db.open()) {
            body = list(connection, userId, before);
        } catch (SQLException exception) {
            getServletContext().log("Document list unavailable: SQLState="
                    + exception.getSQLState() + ", errorCode=" + exception.getErrorCode());
            error(response, 503, "DATABASE_UNAVAILABLE");
            return;
        } catch (IOException exception) {
            getServletContext().log("Document list configuration cannot be read");
            error(response, 503, "DATABASE_UNAVAILABLE");
            return;
        }
        response.setStatus(200);
        response.getWriter().println(body);
    }

    @Override
    protected void doPost(HttpServletRequest request, HttpServletResponse response)
            throws IOException {
        prepare(response);
        response.setHeader("Allow", "GET, HEAD");
        error(response, 405, "USE_GET");
    }

    static int sessionUserId(HttpServletRequest request) {
        HttpSession session = request.getSession(false);
        if (session == null) {
            return 0;
        }
        try {
            Object id = session.getAttribute("user_id");
            Object role = session.getAttribute("role");
            return Boolean.TRUE.equals(session.getAttribute("db_authenticated"))
                    && id instanceof Integer && (Integer) id > 0
                    && ("PARTNER".equals(role) || "ADMIN".equals(role)) ? (Integer) id : 0;
        } catch (IllegalStateException exception) {
            return 0;
        }
    }

    // Every page is scoped to the authenticated session owner, including ADMIN sessions.
    static String list(Connection connection, int userId, Integer before) throws SQLException {
        if (userId <= 0 || (before != null && before <= 0)) {
            throw new IllegalArgumentException("A valid owner and cursor are required");
        }
        String sql = "SELECT d.doc_id, d.project_id, p.project_name, d.file_name, "
                + "d.uploaded_at, d.status FROM documents d "
                + "LEFT JOIN projects p ON p.project_id = d.project_id "
                + "WHERE d.user_id = ?"
                + (before == null ? "" : " AND d.doc_id < ?")
                + " ORDER BY d.doc_id DESC LIMIT 51";
        StringBuilder json = new StringBuilder("{\"documents\":[");
        int count = 0;
        int lastId = 0;
        boolean more = false;
        try (PreparedStatement statement = connection.prepareStatement(sql)) {
            statement.setInt(1, userId);
            if (before != null) {
                statement.setInt(2, before);
            }
            try (ResultSet result = statement.executeQuery()) {
                while (result.next()) {
                    if (count == PAGE_SIZE) {
                        more = true;
                        break;
                    }
                    if (count++ > 0) {
                        json.append(',');
                    }
                    lastId = result.getInt("doc_id");
                    json.append("{\"doc_id\":").append(lastId).append(",\"project_id\":");
                    int projectId = result.getInt("project_id");
                    if (result.wasNull()) {
                        json.append("null");
                    } else {
                        json.append(projectId);
                    }
                    json.append(",\"project_name\":");
                    appendJsonString(json, result.getString("project_name"));
                    json.append(",\"file_name\":");
                    appendJsonString(json, result.getString("file_name"));
                    json.append(",\"uploaded_at\":");
                    appendJsonString(json, result.getString("uploaded_at"));
                    json.append(",\"status\":");
                    appendJsonString(json, result.getString("status"));
                    json.append('}');
                }
            }
        }
        json.append("],\"has_more\":").append(more).append(",\"next_before\":");
        if (more) {
            json.append(lastId);
        } else {
            json.append("null");
        }
        return json.append('}').toString();
    }

    static void appendJsonString(StringBuilder target, String value) {
        if (value == null) {
            target.append("null");
            return;
        }
        target.append('"');
        for (int index = 0; index < value.length(); index++) {
            char c = value.charAt(index);
            if (c == '"' || c == '\\') {
                target.append('\\').append(c);
            } else if (c < 0x20 || Character.isSurrogate(c)) {
                target.append("\\u");
                for (int shift = 12; shift >= 0; shift -= 4) {
                    target.append(Character.forDigit((c >> shift) & 15, 16));
                }
            } else {
                target.append(c);
            }
        }
        target.append('"');
    }

    private static void prepare(HttpServletResponse response) {
        response.setContentType("application/json;charset=UTF-8");
        response.setHeader("Cache-Control", "no-store");
        response.setHeader("X-Content-Type-Options", "nosniff");
    }

    private static void error(HttpServletResponse response, int status, String code)
            throws IOException {
        response.setStatus(status);
        response.getWriter().println("{\"error\":\"" + code + "\"}");
    }
}
