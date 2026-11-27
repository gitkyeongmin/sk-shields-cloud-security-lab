package lab;

import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.util.Collection;
import java.util.Locale;
import javax.servlet.ServletException;
import javax.servlet.annotation.MultipartConfig;
import javax.servlet.annotation.WebServlet;
import javax.servlet.http.HttpServlet;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpServletResponse;
import javax.servlet.http.HttpSession;
import javax.servlet.http.Part;
import javax.xml.XMLConstants;
import javax.xml.parsers.DocumentBuilder;
import javax.xml.parsers.DocumentBuilderFactory;
import javax.xml.parsers.ParserConfigurationException;
import org.xml.sax.SAXException;
import org.xml.sax.helpers.DefaultHandler;

@WebServlet(value = "/upload", loadOnStartup = 2)
@MultipartConfig(location = "/var/lib/tomcat/diaglab/tmp", fileSizeThreshold = 65536,
        maxFileSize = 1048576, maxRequestSize = 1114112)
public final class UploadServlet extends HttpServlet {
    private static final long serialVersionUID = 1L;
    private static final int MAX_FILE_BYTES = 1048576;
    private static final Path UPLOAD_DIRECTORY = Path.of("/var/lib/tomcat/diaglab/uploads");
    private static final Path MULTIPART_DIRECTORY = Path.of("/var/lib/tomcat/diaglab/tmp");

    @Override
    public void init() throws ServletException {
        for (Path directory : new Path[] {UPLOAD_DIRECTORY, MULTIPART_DIRECTORY}) {
            if (!Files.isDirectory(directory) || !Files.isWritable(directory)) {
                throw new ServletException("Upload directory is missing or not writable: " + directory);
            }
        }
    }

    @Override
    protected void doGet(HttpServletRequest request, HttpServletResponse response)
            throws IOException {
        prepare(response);
        response.setHeader("Allow", "POST");
        reply(response, 405, "USE_POST");
    }

    @Override
    protected void doPost(HttpServletRequest request, HttpServletResponse response)
            throws IOException {
        prepare(response);
        int userId = sessionUserId(request);
        if (userId == 0) {
            reply(response, 401, "LOGIN_REQUIRED");
            return;
        }

        String type = request.getContentType();
        if (type == null || !"multipart/form-data".equalsIgnoreCase(type.split(";", 2)[0].trim())) {
            reply(response, 415, "MULTIPART_REQUIRED");
            return;
        }

        request.setCharacterEncoding("UTF-8");
        Collection<Part> parts;
        try {
            parts = request.getParts();
        } catch (IllegalStateException exception) {
            reply(response, 413, "UPLOAD_TOO_LARGE");
            return;
        } catch (ServletException exception) {
            reply(response, 400, "INVALID_MULTIPART");
            return;
        } catch (IOException exception) {
            getServletContext().log("Upload multipart could not be read");
            reply(response, 400, "UPLOAD_READ_FAILED");
            return;
        }

        try {
            Part file = null;
            for (Part part : parts) {
                if (part.getSubmittedFileName() != null) {
                    if (!"file".equals(part.getName()) || file != null) {
                        reply(response, 400, "ONE_XML_FILE_REQUIRED");
                        return;
                    }
                    file = part;
                }
            }
            if (file == null || file.getSize() == 0) {
                reply(response, 400, "FILE_REQUIRED");
                return;
            }
            if (file.getSize() > MAX_FILE_BYTES) {
                reply(response, 413, "UPLOAD_TOO_LARGE");
                return;
            }
            String filename = originalFilename(file.getSubmittedFileName());
            if (filename == null) {
                reply(response, 400, "XML_FILENAME_REQUIRED");
                return;
            }

            // Read the form part directly: a query-string project_id cannot override it.
            Part projectPart = null;
            for (Part part : parts) {
                if ("project_id".equals(part.getName())) {
                    if (projectPart != null || part.getSubmittedFileName() != null) {
                        reply(response, 400, "PROJECT_ID_REQUIRED");
                        return;
                    }
                    projectPart = part;
                }
            }
            int projectId;
            try {
                projectId = readProjectId(projectPart);
            } catch (IOException exception) {
                reply(response, 400, "UPLOAD_READ_FAILED");
                return;
            }
            if (projectId == 0) {
                reply(response, 400, "PROJECT_ID_REQUIRED");
                return;
            }

            byte[] content;
            try (InputStream input = file.getInputStream()) {
                content = input.readNBytes(MAX_FILE_BYTES + 1);
            } catch (IOException exception) {
                reply(response, 400, "UPLOAD_READ_FAILED");
                return;
            }
            if (content.length == 0 || content.length > MAX_FILE_BYTES) {
                reply(response, content.length == 0 ? 400 : 413,
                        content.length == 0 ? "FILE_REQUIRED" : "UPLOAD_TOO_LARGE");
                return;
            }

            try {
                validateXml(content);
            } catch (SAXException | IOException exception) {
                reply(response, 400, "INVALID_XML");
                return;
            } catch (ParserConfigurationException | IllegalArgumentException exception) {
                getServletContext().log("Cannot configure secure XML parser", exception);
                reply(response, 503, "XML_PARSER_UNAVAILABLE");
                return;
            }
            
	    long docId = 0;
            try (Connection connection = Db.open()) {
                docId = store(connection, UPLOAD_DIRECTORY, projectId, userId, filename, content);
            } catch (SQLException exception) {
                // A close failure after a confirmed commit must not undo a successful upload.
                if (docId == 0) {
                    getServletContext().log("Document upload DB failure: SQLState="
                            + exception.getSQLState() + ", errorCode=" + exception.getErrorCode());
                    if ("08007".equals(exception.getSQLState())) {
                        getServletContext().log(exception.getMessage());
                        reply(response, 503, "UPLOAD_STATUS_UNKNOWN");
                    } else {
                        reply(response, 503, "DATABASE_UNAVAILABLE");
                    }
                    return;
                }
                getServletContext().log("Upload committed; DB connection cleanup failed");
            } catch (IOException exception) {
                getServletContext().log("Document upload configuration or storage unavailable");
                reply(response, 503, "UPLOAD_UNAVAILABLE");
                return;
            }
            if (docId == 0) {
		reply(response, 403, "PROJECT_FORBIDDEN");
                return;
            }
            reply(response, 201, "UPLOAD_OK\ndoc_id=" + docId + "\nproject_id=" + projectId);
        } finally {
            for (Part part : parts) {
                try {
                    part.delete();
                } catch (IOException exception) {
                    getServletContext().log("Upload temporary part cleanup failed");
                }
            }
        }
    }

    private static void validateXml(byte[] content)
            throws ParserConfigurationException, SAXException, IOException {
        DocumentBuilderFactory factory = DocumentBuilderFactory.newDefaultInstance();
        factory.setNamespaceAware(true);
        factory.setFeature(XMLConstants.FEATURE_SECURE_PROCESSING, true);
        factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
        factory.setAttribute(XMLConstants.ACCESS_EXTERNAL_DTD, "");
        factory.setAttribute(XMLConstants.ACCESS_EXTERNAL_SCHEMA, "");
        factory.setAttribute("jdk.xml.maxElementDepth", "128");
        factory.setXIncludeAware(false);

        DocumentBuilder builder = factory.newDocumentBuilder();
        builder.setEntityResolver((publicId, systemId) -> {
            throw new SAXException("External XML resources are disabled");
        });
        builder.setErrorHandler(new DefaultHandler());
        builder.parse(new ByteArrayInputStream(content));
    }

    private static int sessionUserId(HttpServletRequest request) {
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

    static String originalFilename(String supplied) {
        if (supplied == null) {
            return null;
        }
        String name = supplied.replace('\\', '/');
        name = name.substring(name.lastIndexOf('/') + 1);
        if (name.length() <= 4 || name.length() > 255
                || !name.toLowerCase(Locale.ROOT).endsWith(".xml")
                || name.codePoints().anyMatch(Character::isISOControl)) {
            return null;
        }
        return name;
    }

    private static int readProjectId(Part part) throws IOException {
        if (part == null || part.getSize() > 10) {
            return 0;
        }
        byte[] bytes;
        try (InputStream input = part.getInputStream()) {
            bytes = input.readNBytes(11);
        }
        String value = new String(bytes, java.nio.charset.StandardCharsets.UTF_8);
        if (!value.matches("[1-9][0-9]{0,9}")) {
            return 0;
        }
        try {
            return Integer.parseInt(value);
        } catch (NumberFormatException exception) {
            return 0;
        }
    }

    // The caller supplies a new connection and closes it after this transaction.
    // Preserve the original bytes of the validated XML document.
    static long store(Connection connection, Path directory, int projectId, int userId,
            String filename, byte[] content) throws SQLException, IOException {
        connection.setAutoCommit(false);
        Path saved = null;
        boolean commitAttempted = false;
        try {
            try (PreparedStatement query = connection.prepareStatement(
            "SELECT project_id FROM projects "
			 + "WHERE project_id = ? AND user_id = ? LOCK IN SHARE MODE")) {
                query.setInt(1, projectId);
                query.setInt(2, userId);
		 try (ResultSet result = query.executeQuery()) {
                    if (!result.next()) {
                        connection.rollback();
                        return 0;
                    }
                }
            }
            saved = Files.createTempFile(directory, "document-", ".xml");
            Files.write(saved, content);
            long docId;
            try (PreparedStatement insert = connection.prepareStatement(
                    "INSERT INTO documents (project_id, user_id, file_name, file_path) VALUES (?, ?, ?, ?)",
                    Statement.RETURN_GENERATED_KEYS)) {
                insert.setInt(1, projectId);
                insert.setInt(2, userId);
                insert.setString(3, filename);
                insert.setString(4, saved.toAbsolutePath().toString());
                if (insert.executeUpdate() != 1) {
                    throw new SQLException("Document insert did not affect one row");
                }
                try (ResultSet keys = insert.getGeneratedKeys()) {
                    if (!keys.next() || (docId = keys.getLong(1)) <= 0) {
                        throw new SQLException("Document ID unavailable");
                    }
                }
            }
            commitAttempted = true;
            try {
                connection.commit();
            } catch (SQLException exception) {
                throw new SQLException("Commit result unknown; retained upload=" + saved.getFileName(),
                        "08007", exception);
            }
            return docId;
        } catch (SQLException | IOException | RuntimeException exception) {
            if (!commitAttempted) {
                try {
                    connection.rollback();
                } catch (SQLException rollbackFailure) {
                    exception.addSuppressed(rollbackFailure);
                }
                if (saved != null) {
                    try {
                        Files.deleteIfExists(saved);
                    } catch (IOException cleanupFailure) {
                        exception.addSuppressed(cleanupFailure);
                    }
                }
            }
            throw exception;
        }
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
}
