#!/usr/bin/env bash
# =============================================================================
# install-db.sh — DB(diaglab-ec2-db-s1) 역할 멱등 설치 스크립트 (RHEL 9)
#   역할: MySQL 8.4 설치/기동 + agency_db 생성 + 앱 계정(WasToDb) 최소권한/SSL.
#         데이터 적재는 load-db.sh 로 분리.
#   접속 직후:  sudo -E bash scripts/db/install-db.sh
#   root 접근: .env DB_ROOT_PASSWORD(신규 community 임시비번 자동 초기화) 또는 소켓(구 환경).
# =============================================================================
. "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/common.sh"
require_root
load_env
require_vars DB_NAME APP_DB_USER APP_DB_PASSWORD APP_DB_ALLOWED_HOST

ROOTMODE=""   # pw | socket  (2단계에서 확정)
mysql_root() { if [ "$ROOTMODE" = pw ]; then mysql -u root -p"$DB_ROOT_PASSWORD" "$@"; else mysql -u root "$@"; fi; }

log "0) 의존성 선검사 (깨끗한 AMI 대비)"
preflight git "envsubst:gettext" tar gzip curl

log "1) MySQL ${MYSQL_VERSION:-8.4} 설치"
if rpm -q mysql-community-server >/dev/null 2>&1 || rpm -q mysql-server >/dev/null 2>&1; then
  ok "MySQL 이미 설치됨"
else
  # 정확한 8.4.x 재현: MySQL community repo. (실패 시 AppStream mysql-server 로 폴백)
  if dnf install -y "https://dev.mysql.com/get/mysql84-community-release-el9-1.noarch.rpm" 2>/dev/null; then
    rpm --import https://repo.mysql.com/RPM-GPG-KEY-mysql-2023 2>/dev/null || true
    dnf install -y mysql-community-server mysql-community-client || die "mysql-community-server 설치 실패"
  else
    warn "community repo 실패 → AppStream mysql-server 사용(버전 상이 가능)"
    ensure_pkg mysql-server
  fi
fi

log "2) 서비스 기동 (mysqld)"
systemctl enable mysqld >/dev/null 2>&1 || systemctl enable mysql >/dev/null 2>&1 || true
systemctl start  mysqld 2>/dev/null || systemctl start mysql
# root 접근 확립:
#   (a) .env DB_ROOT_PASSWORD 로 접속되면 그대로 사용
#   (b) 소켓 인증(구 환경/auth_socket)
#   (c) 신규 community: 로그의 임시비번을 읽어 DB_ROOT_PASSWORD 로 자동 초기화(ALTER USER)
if [ -n "${DB_ROOT_PASSWORD:-}" ] && mysql -u root -p"$DB_ROOT_PASSWORD" -e 'SELECT 1' >/dev/null 2>&1; then
  ROOTMODE=pw;     ok "root 인증: .env DB_ROOT_PASSWORD"
elif mysql -u root -e 'SELECT 1' >/dev/null 2>&1; then
  ROOTMODE=socket; ok "root 인증: 소켓"
elif [ -n "${DB_ROOT_PASSWORD:-}" ]; then
  tmppw="$(grep 'temporary password' /var/log/mysqld.log 2>/dev/null | tail -1 | sed 's/^.*: //')"
  if [ -n "$tmppw" ] \
     && mysql --connect-expired-password -u root -p"$tmppw" \
          -e "ALTER USER 'root'@'localhost' IDENTIFIED BY '${DB_ROOT_PASSWORD}';" >/dev/null 2>&1 \
     && mysql -u root -p"$DB_ROOT_PASSWORD" -e 'SELECT 1' >/dev/null 2>&1; then
    ROOTMODE=pw;   ok "신규 community 임시비번 → DB_ROOT_PASSWORD 로 root 초기화 완료"
  else
    warn "임시비번 자동 초기화 실패 (임시비번 없음 또는 DB_ROOT_PASSWORD 가 정책 미충족)."
    warn "  정책: 최소 8자 + 대문자 + 소문자 + 숫자 + 특수문자 (validate_password)."
    die  "DB_ROOT_PASSWORD 를 강한 값으로 .env 에 설정하고 재실행하세요."
  fi
else
  warn "root 인증 실패 — 신규 community 설치로 보입니다. 권장 해결:"
  warn "  .env 에  DB_ROOT_PASSWORD=<강한 비번>  설정 후 재실행 → 임시비번 자동 초기화"
  warn "  (수동 확인)  sudo grep 'temporary password' /var/log/mysqld.log"
  die  "root 인증을 먼저 구성하세요."
fi

log "3) agency_db + 스키마 + 앱 계정(최소권한, REQUIRE SSL) 멱등 구성"
# 3a) DB 생성
mysql_root -e "CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
# 3b) 스키마(테이블) 적재 — 테이블 단위 GRANT "전에" 필요(없으면 ERROR 1146 projects doesn't exist)
if [ -f "$REPO_ROOT/database/schema.sql" ]; then
  mysql_root "${DB_NAME}" < "$REPO_ROOT/database/schema.sql" && ok "스키마 적재: database/schema.sql"
else
  warn "database/schema.sql 없음 → load-db.sh 로 스키마를 먼저 적재해야 GRANT 가 성공합니다."
fi
# 3c) 최소 시드(멱등, 선택; SEED_DB=0 으로 끄기). 전체 데이터는 load-db.sh 로.
if [ "${SEED_DB:-1}" = "1" ] && [ -f "$REPO_ROOT/database/seed.sql" ]; then
  mysql_root "${DB_NAME}" < "$REPO_ROOT/database/seed.sql" && ok "최소 시드 적재: database/seed.sql"
fi
# 3d) 앱 계정 + 최소권한 (테이블 존재 후 GRANT)
mysql_root <<SQL
CREATE USER IF NOT EXISTS '${APP_DB_USER}'@'${APP_DB_ALLOWED_HOST}' IDENTIFIED BY '${APP_DB_PASSWORD}' REQUIRE SSL;
ALTER USER '${APP_DB_USER}'@'${APP_DB_ALLOWED_HOST}' IDENTIFIED BY '${APP_DB_PASSWORD}' REQUIRE SSL;
GRANT SELECT          ON \`${DB_NAME}\`.projects  TO '${APP_DB_USER}'@'${APP_DB_ALLOWED_HOST}';
GRANT SELECT          ON \`${DB_NAME}\`.users     TO '${APP_DB_USER}'@'${APP_DB_ALLOWED_HOST}';
GRANT SELECT, INSERT  ON \`${DB_NAME}\`.documents TO '${APP_DB_USER}'@'${APP_DB_ALLOWED_HOST}';
-- 최소권한: UPDATE/DELETE/ALTER/전역권한/GRANT OPTION 부여하지 않음
FLUSH PRIVILEGES;
SQL
ok "계정/권한 구성 완료"
mysql_root -e "SHOW GRANTS FOR '${APP_DB_USER}'@'${APP_DB_ALLOWED_HOST}';"

log "4) TLS 상태 확인 (WAS 가 sslMode=REQUIRED 로 접속)"
mysql_root -e "SHOW VARIABLES LIKE 'have_ssl'; SHOW VARIABLES LIKE 'ssl_cert';" || true
ok "DB 설치 완료. 다음: scripts/db/load-db.sh 로 스키마/데이터 적재."
