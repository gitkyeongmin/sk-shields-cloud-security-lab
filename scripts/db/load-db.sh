#!/usr/bin/env bash
# =============================================================================
# load-db.sh — 추출한 덤프를 "신규" DB 에 적재 (신규 db-s1 에서 실행)
#   사용:  sudo -E bash scripts/db/load-db.sh <dump-agency_db-*.sql.gz>
#   ※ 적재는 기존 테이블/데이터를 덮어쓸 수 있으므로 비어있지 않으면 확인을 요구한다.
#      무인 실행은 FORCE=1 로 허용.
# =============================================================================
. "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/common.sh"
require_root
load_env
: "${DB_NAME:=agency_db}"
DUMP="${1:-}"
[ -n "$DUMP" ] && [ -f "$DUMP" ] || die "덤프 파일 경로를 인자로 주세요: load-db.sh <dump-*.sql.gz>"
mysql_root() { if [ -n "${DB_ROOT_PASSWORD:-}" ]; then mysql -u root -p"$DB_ROOT_PASSWORD" "$@"; else mysql -u root "$@"; fi; }

log "0) 의존성 선검사"
preflight gzip "mysql:mysql"

log "1) 대상 DB 상태 확인"
existing=$(mysql_root -N -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='${DB_NAME}';" 2>/dev/null || echo 0)
echo "    ${DB_NAME} 기존 테이블 수: $existing"
if [ "${existing:-0}" -gt 0 ] && [ "${FORCE:-0}" != "1" ]; then
  die "${DB_NAME} 에 이미 테이블이 있습니다. 덮어쓰려면 FORCE=1 로 재실행하세요."
fi

log "2) 덤프 적재 (${DUMP})"
if [ "${DUMP##*.}" = "gz" ]; then zcat "$DUMP" | mysql_root; else mysql_root < "$DUMP"; fi

log "3) 적재 결과 행 수"
mysql_root -N -e "SELECT CONCAT(table_name,'=',table_rows) FROM information_schema.tables WHERE table_schema='${DB_NAME}';"
ok "적재 완료. (앱 계정/권한은 install-db.sh 에서 구성됨 — 덤프에는 계정이 포함되지 않음)"
echo "    참고: 상태 컬럼 등 증분 변경은 database/documents/*.sql 로 추가 적용 가능."
