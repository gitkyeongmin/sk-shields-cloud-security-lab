package lab;

import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.InvalidPathException;
import java.nio.file.LinkOption;
import java.nio.file.NoSuchFileException;
import java.nio.file.Path;
import java.nio.file.attribute.BasicFileAttributes;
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
import javax.xml.XMLConstants;
import javax.xml.parsers.DocumentBuilder;
import javax.xml.parsers.DocumentBuilderFactory;
import javax.xml.parsers.ParserConfigurationException;
import org.w3c.dom.Document;
import org.w3c.dom.Node;
import org.xml.sax.SAXException;
import org.xml.sax.helpers.DefaultHandler;

/**
 * LAB-ONLY INTENTIONALLY VULNERABLE VARIANT (the "8081" vulnerable environment).
 *
 * <p>Deliberately weakened counterpart of the patched
 * {@code optional/preview/PreviewServlet.java}. It re-parses the stored document at
 * preview time with an UNSAFE XML parser so a previously uploaded malicious document
 * (DOCTYPE + http external general entity) resolves {@code &xxe;} and reflects the
 * fetched internal-API response in-band into the preview output. For the isolated
 * Before/After report only.
 *
 * <p>Kept from the patched version: the {@code X-Document-Preview} same-origin guard
 * and the per-owner document lookup ({@code WHERE doc_id = ? AND user_id = ?}) --
 * the attacker previews a document they uploaded under their own session, so this
 * guard is not the control being bypassed; the XML parser is.
 *
 * <p>Weakened only inside {@link #render(byte[])}: see the VULN comments there.
 */
@WebServlet("/preview")
public final class PreviewServlet extends HttpServlet {
    private static final long serialVersionUID = 1L;
    private static final Path UPLOADS = Path.of("/var/lib/tomcat/diaglab/uploads");
    private static final int MAX_BYTES = 1024 * 1024;
    private static final int DISPLAY_LIMIT = 64 * 1024;

    record Result(int status, String text) {}

    @Override
    protected void doPost(HttpServletRequest request, HttpServletResponse response) throws IOException {
        response.setContentType("text/plain;charset=UTF-8");
        response.setHeader("Cache-Control", "no-store");
        response.setHeader("X-Content-Type-Options", "nosniff");
        int owner = sessionUserId(request);
        if (owner == 0) {
            reply(response, new Result(401, "LOGIN_REQUIRED"));
            return;
        }
        // KEPT: a browser can only set this header from an allowed origin.
        if (!"1".equals(request.getHeader("X-Document-Preview"))) {
            reply(response, new Result(403, "PREVIEW_REQUEST_REQUIRED"));
            return;
        }
        int docId = documentId(request.getParameterMap());
        if (docId == 0) {
            reply(response, new Result(400, "INVALID_DOCUMENT_ID"));
            return;
        }
        Result result;
        try (Connection db = Db.open()) {
            result = preview(db, UPLOADS, owner, docId);
        } catch (SQLException | IOException | ParserConfigurationException exception) {
            getServletContext().log("Preview unavailable: " + exception.getClass().getSimpleName());
            result = new Result(503, "PREVIEW_UNAVAILABLE");
        }
        reply(response, result);
    }

    private static void reply(HttpServletResponse response, Result result) throws IOException {
        response.setStatus(result.status());
        response.getWriter().print(result.text());
    }

    static int documentId(Map<String, String[]> parameters) {
        String[] ids = parameters.get("doc_id");
        if (parameters.size() != 1 || ids == null || ids.length != 1 || ids[0] == null
                || !ids[0].matches("[1-9][0-9]{0,9}")) {
            return 0;
        }
        try {
            return Integer.parseInt(ids[0]);
        } catch (NumberFormatException exception) {
            return 0;
        }
    }

    // Self-contained session check (the box DocumentsServlet.sessionUserId is private).
    // Same contract as UploadServlet: a DB-authenticated PARTNER/ADMIN session is required.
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

    // KEPT: per-owner document lookup. The best-effort status update tolerates a
    // lab DB account without UPDATE on documents so the rendered result still returns.
    static Result preview(Connection db, Path directory, int owner, int id)
            throws SQLException, IOException, ParserConfigurationException {
        String stored;
        try (PreparedStatement select = db.prepareStatement(
                "SELECT file_path FROM documents WHERE doc_id = ? AND user_id = ?")) {
            select.setInt(1, id);
            select.setInt(2, owner);
            try (ResultSet row = select.executeQuery()) {
                if (!row.next()) {
                    return new Result(404, "DOCUMENT_NOT_FOUND");
                }
                stored = row.getString(1);
            }
        }
        Result result = readDocument(directory, stored);
        if (result.status() == 200 || result.status() == 422) {
            try (PreparedStatement update = db.prepareStatement(
                    "UPDATE documents SET status = ? WHERE doc_id = ? AND user_id = ?")) {
                update.setString(1, result.status() == 200 ? "PREVIEWED" : "PARSE_FAILED");
                update.setInt(2, id);
                update.setInt(3, owner);
                update.executeUpdate();
            } catch (SQLException ignored) {
                // Lab DB account may lack UPDATE on documents; the preview still returns.
            }
        }
        return result;
    }

    private static Result readDocument(Path directory, String stored)
            throws IOException, ParserConfigurationException {
        Result unavailable = new Result(410, "DOCUMENT_FILE_UNAVAILABLE");
        if (stored == null || stored.isBlank()) return unavailable;
        Path path;
        try {
            path = Path.of(stored);
        } catch (InvalidPathException exception) {
            return unavailable;
        }
        // KEPT: UploadServlet creates direct children with server-generated names.
        if (!path.isAbsolute() || !directory.equals(path.getParent())) return unavailable;
        byte[] xml;
        try {
            BasicFileAttributes attrs = Files.readAttributes(path, BasicFileAttributes.class,
                    LinkOption.NOFOLLOW_LINKS);
            if (!attrs.isRegularFile()) return unavailable;
            if (attrs.size() > MAX_BYTES) return new Result(413, "DOCUMENT_TOO_LARGE");
            try (InputStream input = Files.newInputStream(path, LinkOption.NOFOLLOW_LINKS)) {
                xml = input.readNBytes(MAX_BYTES + 1);
            }
        } catch (NoSuchFileException exception) {
            return unavailable;
        }
        if (xml.length > MAX_BYTES) return new Result(413, "DOCUMENT_TOO_LARGE");
        try {
            return new Result(200, render(xml));
        } catch (SAXException exception) {
            return new Result(422, "INVALID_OR_UNSUPPORTED_XML");
        }
    }

    static String render(byte[] xml) throws ParserConfigurationException, SAXException {
        DocumentBuilderFactory factory = DocumentBuilderFactory.newDefaultInstance();
        factory.setNamespaceAware(true);
        factory.setFeature(XMLConstants.FEATURE_SECURE_PROCESSING, true);
        // ---- LAB-ONLY VULNERABLE XML PARSER CONFIG (mirrors the 8081 UploadServlet) ----
        // VULN 1: allow the DOCTYPE declaration carried by the stored payload.
        factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", false);
        // VULN 2: allow external general entities (the &xxe; SYSTEM reference).
        factory.setFeature("http://xml.org/sax/features/external-general-entities", true);
        // VULN 3: permit the http protocol for external references (file:// stays blocked).
        factory.setAttribute(XMLConstants.ACCESS_EXTERNAL_DTD, "http");
        // KEPT HARD: no external parameter entities / external DTD loading -> OOB exfil stays blocked.
        factory.setFeature("http://xml.org/sax/features/external-parameter-entities", false);
        factory.setFeature("http://apache.org/xml/features/nonvalidating/load-external-dtd", false);
        factory.setAttribute(XMLConstants.ACCESS_EXTERNAL_SCHEMA, "");
        factory.setAttribute("jdk.xml.maxElementDepth", "64");
        factory.setXIncludeAware(false);
        // VULN 4 (REQUIRED for the in-band leak): expand entity references so the fetched
        // text becomes a TEXT node under <content>; otherwise it stays an ENTITY_REFERENCE
        // node (type 5) that appendFields() skips and nothing is reflected.
        factory.setExpandEntityReferences(true);
        factory.setCoalescing(true);
        DocumentBuilder parser = factory.newDocumentBuilder();
        // VULN 5: the blocking EntityResolver of the patched version is removed, so the
        // parser performs the outbound http fetch (the SSRF) instead of throwing.
        parser.setErrorHandler(new DefaultHandler());
        Document doc;
        try {
            doc = parser.parse(new ByteArrayInputStream(xml));
        } catch (IOException invalidEncoding) {
            throw new SAXException("Unreadable XML", invalidEncoding);
        }
        if (doc.getElementsByTagNameNS("http://www.w3.org/2001/XInclude", "*").getLength() > 0) {
            throw new SAXException("XInclude is unsupported");
        }
        StringBuilder text = new StringBuilder();
        appendFields(doc.getDocumentElement(), text);
        if (text.length() > DISPLAY_LIMIT) {
            int end = DISPLAY_LIMIT;
            if (Character.isHighSurrogate(text.charAt(end - 1))) end--;
            return text.substring(0, end) + "\n[이후 내용 생략]";
        }
        return text.length() == 0 ? "표시할 텍스트가 없습니다." : text.toString();
    }

    private static void appendFields(Node element, StringBuilder text) {
        for (Node item = element.getFirstChild(); item != null && text.length() <= DISPLAY_LIMIT;
                item = item.getNextSibling()) {
            if (item.getNodeType() == Node.ELEMENT_NODE) {
                appendFields(item, text);
            } else if (item.getNodeType() == Node.TEXT_NODE || item.getNodeType() == Node.CDATA_SECTION_NODE) {
                String value = item.getNodeValue().strip();
                if (value.isEmpty()) continue;
                String label = switch (element.getNodeName()) {
                    case "title" -> "제목";
                    case "content" -> "내용";
                    default -> element.getNodeName();
                };
                if (text.length() != 0) text.append('\n');
                text.append(label).append(": ").append(value);
            }
        }
    }
}
