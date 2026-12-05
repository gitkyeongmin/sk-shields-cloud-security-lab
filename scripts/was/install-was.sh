#!/usr/bin/env bash
# =============================================================================
# install-was.sh — WAS(diaglab-ec2-was-s1) 역할 멱등 설치 스크립트 (RHEL 9)
#   역할: JDK17 + Tomcat9. 소스에서 WAR 빌드(app / a01-vuln / a01-upload) 후 배포.
#         /etc/tomcat/diaglab-db.properties 주입(비밀값은 .env 에서).
#   접속 직후:  sudo -E bash scripts/was/install-was.sh
# =============================================================================
. "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/common.sh"
require_root
load_env
require_vars DB_HOST DB_PORT DB_NAME DB_SSLMODE APP_DB_USER APP_DB_PASSWORD

log "0) 의존성 선검사 (깨끗한 AMI 대비) — 빌드는 javac/jar(JDK) 사용, maven 불필요"
preflight git "envsubst:gettext" tar unzip curl

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TPL="$HERE/templates"
DIAGLAB_HOME="${DIAGLAB_HOME:-/opt/diaglab}"
WEBAPPS="${TOMCAT_WEBAPPS:-/var/lib/tomcat/webapps}"
API_JAR="${SERVLET_API_JAR:-/usr/share/java/tomcat/tomcat-servlet-api.jar}"
CONNECTOR="${CONNECTOR_JAR_PATH:-/opt/diaglab/lib/mysql-connector-j-${CONNECTOR_JAR_VERSION}.jar}"

log "1) 패키지 설치 (JDK17 + Tomcat9 + servlet-api + 빌드도구)"
ensure_pkg "${JDK_PKG:-java-17-openjdk-devel}" "${TOMCAT_PKG:-tomcat}" tomcat-servlet-4.0-api git gettext
java -version 2>&1 | head -1
require_cmd_version javac '17[.]' javac -version   # 취약점 동일 재현: JDK 17 고정

log "2) 디렉터리 준비"
ensure_dir "$DIAGLAB_HOME/lib" root root 0755
ensure_dir /var/lib/tomcat/diaglab/uploads tomcat tomcat 0750
ensure_dir /var/lib/tomcat/diaglab/tmp     tomcat tomcat 0750
restorecon -Rv /var/lib/tomcat/diaglab >/dev/null 2>&1 || true

log "3) MySQL Connector/J 확보"
if [ -f "$CONNECTOR" ]; then
  ok "커넥터 존재: $CONNECTOR"
elif [ -n "${CONNECTOR_JAR_URL:-}" ]; then
  log "커넥터 다운로드: $CONNECTOR_JAR_URL"
  curl -fsSL "$CONNECTOR_JAR_URL" -o "$CONNECTOR" || die "커넥터 다운로드 실패"
else
  log "CONNECTOR_JAR_URL 미지정 → dnf 로 mysql-connector-j 설치(패키지 설치일 뿐 보안설정 변경 아님)"
  if ! rpm -q mysql-connector-j >/dev/null 2>&1; then
    rpm -q mysql84-community-release >/dev/null 2>&1 || dnf install -y "https://dev.mysql.com/get/mysql84-community-release-el9-1.noarch.rpm" 2>/dev/null || true
    rpm --import https://repo.mysql.com/RPM-GPG-KEY-mysql-2023 2>/dev/null || true
    dnf install -y mysql-connector-j || die "mysql-connector-j 설치 실패 — .env CONNECTOR_JAR_URL 로 직접 제공하세요."
  fi
  CONNECTOR="$(rpm -ql mysql-connector-j 2>/dev/null | grep -E '\.jar$' | head -1)"
  [ -f "$CONNECTOR" ] || CONNECTOR="$(find /usr/share/java -iname 'mysql-connector-j*.jar' 2>/dev/null | head -1)"
  [ -f "$CONNECTOR" ] && ok "커넥터(dnf 설치): $CONNECTOR" || die "커넥터 jar 경로를 찾지 못함 — CONNECTOR_JAR_URL 사용"
fi

log "4) DB 연결 설정 주입 (/etc/tomcat/diaglab-db.properties, 0640 root:tomcat)"
RENDER_MODE=0640 RENDER_OWNER=root RENDER_GROUP=tomcat \
  render_tmpl "$TPL/diaglab-db.properties.tmpl" "${DB_PROPERTIES_PATH:-/etc/tomcat/diaglab-db.properties}" \
  "DB_HOST DB_PORT DB_NAME DB_SSLMODE APP_DB_USER APP_DB_PASSWORD"

log "5) WAR 빌드 (저장소 소스 → 임시 산출물)"
BUILD_TMP="$(mktemp -d)"; trap 'rm -rf -- "$BUILD_TMP"' EXIT
SRC_SHARED="$REPO_ROOT/migration/was/shared/src/lab"
# 5a) a01-upload.war (패치군) — build-8082.sh
bash "$REPO_ROOT/migration/tools/build-8082.sh" "$API_JAR" "$CONNECTOR" "$BUILD_TMP/a01-upload.war" \
  "$REPO_ROOT/migration/web/responses/8082/upload.html"
# 5b) a01-vuln.war (취약 체인) — build-8081.sh
bash "$REPO_ROOT/migration/tools/build-8081.sh" "$API_JAR" "$CONNECTOR" "$BUILD_TMP/a01-vuln.war" \
  "$REPO_ROOT/migration/web/responses/8081/upload.html"
# 5c) app.war (루트 앱: shared + 취약 업로드, 내부/프리뷰 없음)
APPDIR="$BUILD_TMP/app/WEB-INF"; mkdir -p "$APPDIR/classes" "$APPDIR/lib"
STAGE="$BUILD_TMP/app-src/lab"; mkdir -p "$STAGE"
cp "$SRC_SHARED/Db.java" "$SRC_SHARED/LoginServlet.java" "$SRC_SHARED/DocumentsServlet.java" "$SRC_SHARED/PasswordHasher.java" "$STAGE/"
cp "$REPO_ROOT/migration/was/8081UploadServlet.java" "$STAGE/UploadServlet.java"
javac --release 17 -encoding UTF-8 -cp "$API_JAR" -d "$APPDIR/classes" "$STAGE"/*.java
cp "$CONNECTOR" "$APPDIR/lib/"
install -m 0644 "$REPO_ROOT/migration/web/responses/8081/upload.html" "$BUILD_TMP/app/upload.html" 2>/dev/null || true
( cd "$BUILD_TMP/app" && jar --create --file "$BUILD_TMP/app.war" . )

log "6) WAR 배포 (webapps, root:tomcat 0644)"
for w in app a01-vuln a01-upload; do
  install -o root -g tomcat -m 0644 "$BUILD_TMP/$w.war" "$WEBAPPS/$w.war"
  restorecon -v "$WEBAPPS/$w.war" >/dev/null 2>&1 || true
  ok "배포: $WEBAPPS/$w.war"
done

log "7) Tomcat enable + (re)start"
ensure_service tomcat
systemctl restart tomcat
log "   autoDeploy 대기..."; sleep 12

log "8) 스모크 테스트"
for ctx in app a01-vuln a01-upload; do
  code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${WAS_HTTP_PORT:-8080}/$ctx/login" || echo ERR)
  echo "    /$ctx/login (401 기대: 서블릿 도달) -> $code"
done
ok "WAS 설치 완료. (DB 가 먼저 떠 있고 WasToDb 권한/SSL 이 맞아야 로그인까지 성공)"
