#!/usr/bin/env bash
# =============================================================================
# install-web.sh — WEB(diaglab-ec2-web-s1) 역할 멱등 설치 스크립트 (RHEL 9)
#   역할: Apache reverse proxy (:80 /app, :8081 /a01-vuln, :8082 /a01-upload) +
#         정적 UI 서빙. WAS(:8080) 으로 프록시.
#   접속 직후:  sudo -E bash scripts/web/install-web.sh
# =============================================================================
. "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/common.sh"
require_root
load_env
require_vars WEB_PRIVATE_IP WEB_8081_PORT WEB_8082_PORT WAS_PRIVATE_IP WAS_HTTP_PORT WEB_HTTP_PORT

log "0) 의존성 선검사 (깨끗한 AMI 대비)"
preflight git "envsubst:gettext" tar unzip curl "semanage:policycoreutils-python-utils"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TPL="$HERE/templates"

log "1) 패키지 설치 (Apache + 도구)"
ensure_pkg "${HTTPD_PKG:-httpd}" mod_ssl gettext policycoreutils-python-utils

log "1b) mod_ssl 기본 인증서 보장 (깨끗한 AMI 에서 localhost.crt 미생성 시 self-signed 생성)"
# mod_ssl 기본 /etc/httpd/conf.d/ssl.conf 는 localhost.crt/key 를 참조한다.
# RHEL %post(sscg)가 생성하지 못한 경우 httpd -t 가 실패하므로 여기서 보장한다.
if [ ! -s /etc/pki/tls/certs/localhost.crt ] || [ ! -s /etc/pki/tls/private/localhost.key ]; then
  openssl req -x509 -nodes -newkey rsa:2048 -days 3650 \
    -keyout /etc/pki/tls/private/localhost.key \
    -out    /etc/pki/tls/certs/localhost.crt \
    -subj "/CN=localhost" >/dev/null 2>&1 \
    && { chmod 600 /etc/pki/tls/private/localhost.key; \
         restorecon /etc/pki/tls/certs/localhost.crt /etc/pki/tls/private/localhost.key 2>/dev/null || true; \
         ok "localhost self-signed 인증서 생성"; } \
    || warn "localhost 인증서 생성 실패(openssl 확인) — httpd -t 에서 ssl.conf 오류 가능"
else
  ok "localhost 인증서 존재"
fi

log "2) SELinux: 프록시 연결 허용"
# 기존 환경 검증: httpd_can_network_relay=on 으로 WAS:8080 프록시 동작.
setsebool -P httpd_can_network_relay on 2>/dev/null || warn "setsebool relay 실패(권한/정책 확인)"
# 8081/8082 포트 레이블(없을 때만 추가)
for p in "$WEB_8081_PORT" "$WEB_8082_PORT"; do
  if ! semanage port -l 2>/dev/null | grep -qE "http_port_t .*\b$p\b"; then
    semanage port -a -t http_port_t -p tcp "$p" 2>/dev/null \
      || semanage port -m -t http_port_t -p tcp "$p" 2>/dev/null \
      || warn "포트 레이블 추가 실패: $p (이미 다른 타입일 수 있음)"
  fi
done

log "3) vhost 설정 렌더 (/etc/httpd/conf.d/)"
render_tmpl "$TPL/reverse-proxy.conf.tmpl"    /etc/httpd/conf.d/reverse-proxy.conf    "WEB_HTTP_PORT WAS_PRIVATE_IP WAS_HTTP_PORT"
render_tmpl "$TPL/xml-secure-8081.conf.tmpl"  /etc/httpd/conf.d/xml-secure-8081.conf  "WEB_PRIVATE_IP WEB_8081_PORT WAS_PRIVATE_IP WAS_HTTP_PORT"
render_tmpl "$TPL/a01-demo-8082.conf.tmpl"    /etc/httpd/conf.d/a01-demo-8082.conf    "WEB_PRIVATE_IP WEB_8082_PORT WAS_PRIVATE_IP WAS_HTTP_PORT"

log "4) 정적 UI 배치 (저장소 → DocumentRoot)"
ensure_dir /var/www/html root root 0755
ensure_dir /var/www/html/a01-upload root root 0755
# 8081 (취약) UI : /a01-vuln 백엔드 호출
install -m 0644 "$REPO_ROOT/migration/web/responses/8081/login.html"     /var/www/html/login.html
install -m 0644 "$REPO_ROOT/migration/web/responses/8081/upload.html"    /var/www/html/upload.html
install -m 0644 "$REPO_ROOT/migration/web/responses/8081/documents.html" /var/www/html/documents.html
# 8082 (패치) UI : /a01-upload 백엔드 호출
install -m 0644 "$REPO_ROOT/migration/web/responses/8082/upload.html"    /var/www/html/a01-upload/upload.html
[ -f "$REPO_ROOT/migration/web/project/documents.html" ] && \
  install -m 0644 "$REPO_ROOT/migration/web/project/documents.html"      /var/www/html/a01-upload/documents.html || true
restorecon -Rv /var/www/html >/dev/null 2>&1 || true

log "5) 설정 문법 검사"
httpd -t || die "httpd 설정 오류 — 위 메시지를 확인하세요."

log "6) 서비스 enable + (re)load"
ensure_service httpd
reload_service httpd

log "7) 로컬 스모크 테스트"
for u in "login.html" "upload.html" "documents.html"; do
  code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${WEB_8081_PORT}/$u" || echo ERR)
  printf '    /%-14s -> %s\n' "$u" "$code"
done
code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${WEB_8081_PORT}/a01-vuln/documents" || echo ERR)
echo "    /a01-vuln/documents (401 기대) -> $code"
code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${WEB_8081_PORT}/a01-vuln/internal/project?project_id=1" || echo ERR)
echo "    /a01-vuln/internal  (403 기대) -> $code"
ok "WEB 설치 완료. (WAS 가 먼저 떠 있어야 프록시 200/401 이 정상)"
