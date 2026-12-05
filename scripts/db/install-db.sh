#!/usr/bin/env bash
# =============================================================================
# install-db.sh — DB(diaglab-ec2-db-s1) 역할 멱등 설치 스크립트 (RHEL 9)
#   역할: MySQL 8.4 설치/기동 + agency_db 생성 + 앱 계정(WasToDb) 최소권한/SSL.
#         데이터 적재는 load-db.sh 로 분리.
#   접속 직후:  sudo -E bash scripts/db/install-db.sh
#   root 접근: 기본 소켓(sudo mysql). 원격/비번 인증이면 .env DB_ROOT_PASSWORD 설정.
# =============================================================================
. "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/common.sh"
require_root
load_env
require_vars DB_NAME APP_DB_USER APP_DB_PASSWORD APP_DB_ALLOWED_HOST

mysql_root() { if [ -n "${DB_ROOT_PASSWORD:-}" ]; then mysql -u root -p"$DB_ROOT_PASSWORD" "$@"; else mysql -u root "$@"; fi; }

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
# 소켓 root 접속 확인
if ! mysql_root -e 'SELECT 1' >/dev/null 2>&1; then
  warn "root 접속 실패. 신규 community 설치면 임시 비번이 있습니다:"
  warn "  sudo grep 'temporary password' /var/log/mysqld.log"
  warn "  sudo mysql_secure_installation  수행 후, .env DB_ROOT_PASSWORD 설정하고 재실행"
  die "root 인증을 먼저 구성하세요."
fi

log "3) agency_db + 앱 계정(최소권한, REQUIRE SSL) 멱등 구성"
mysql_root <<SQL
CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
CREATE USER IF NOT EXISTS '${APP_DB_USER}'@'${APP_DB_ALLOWED_HOST}' IDENTIFIED BY '${APP_DB_PASSWORD}' REQUIRE SSL;
ALTER USER '${APP_DB_USER}'@'${APP_DB_ALLOWED_HOST}' IDENTIFIED BY '${APP_DB_PASSWORD}' REQUIRE SSL;
GRANT SELECT          ON \`${DB_NAME}\`.projects  TO '${APP_DB_USER}'@'${APP_DB_ALLOWED_HOST}';
GRANT SELECT          ON \`${DB_NAME}\`.users     TO '${APP_DB_USER}'@'${APP_DB_ALLOWED_HOST}';
GRANT SELECT, INSERT  ON \`${DB_NAME}\`.documents TO '${APP_DB_USER}'@'${APP_DB_ALLOWED_HOST}';
-- 최소권한: UPDATE/DELETE/ALTER/전역권한/ GRANT OPTION 부여하지 않음
FLUSH PRIVILEGES;
SQL
ok "계정 구성 완료"
mysql_root -e "SHOW GRANTS FOR '${APP_DB_USER}'@'${APP_DB_ALLOWED_HOST}';"

log "4) TLS 상태 확인 (WAS 가 sslMode=REQUIRED 로 접속)"
mysql_root -e "SHOW VARIABLES LIKE 'have_ssl'; SHOW VARIABLES LIKE 'ssl_cert';" || true
ok "DB 설치 완료. 다음: scripts/db/load-db.sh 로 스키마/데이터 적재."
