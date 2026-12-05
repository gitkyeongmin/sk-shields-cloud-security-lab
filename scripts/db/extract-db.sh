#!/usr/bin/env bash
# =============================================================================
# extract-db.sh — 기존 DB 에서 스키마+데이터를 "무중단"으로 추출 (기존 db-s1 에서 실행)
#   --single-transaction: InnoDB 일관 스냅샷, 운영 lock 없음.
#   산출물: ./dump-<DB_NAME>-<ts>.sql.gz  (.gitignore 로 커밋 제외)
#   접속 직후:  sudo -E bash scripts/db/extract-db.sh
#   ※ 서비스 중단 금지 요건 충족: 읽기 전용 스냅샷만 수행.
# =============================================================================
. "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/common.sh"
load_env
: "${DB_NAME:=agency_db}"
mysqldump_root() { if [ -n "${DB_ROOT_PASSWORD:-}" ]; then mysqldump -u root -p"$DB_ROOT_PASSWORD" "$@"; else mysqldump -u root "$@"; fi; }
mysql_root()     { if [ -n "${DB_ROOT_PASSWORD:-}" ]; then mysql -u root -p"$DB_ROOT_PASSWORD" "$@"; else mysql -u root "$@"; fi; }

log "0) 의존성 선검사"
preflight gzip tar "mysqldump:mysql"

ts="$(date +%Y%m%d-%H%M%S)"
out="dump-${DB_NAME}-${ts}.sql.gz"

log "1) 추출 전 행 수 기록(무결성 대조용)"
mysql_root -N -e "SELECT CONCAT(table_name,'=',table_rows) FROM information_schema.tables WHERE table_schema='${DB_NAME}';" 2>/dev/null || true

log "2) mysqldump (--single-transaction, 무중단)"
mysqldump_root --single-transaction --quick --routines --triggers --events \
  --set-gtid-purged=OFF --default-character-set=utf8mb4 \
  --databases "${DB_NAME}" | gzip > "$out"
[ -s "$out" ] || die "덤프 실패(빈 파일): $out"

log "3) 무결성 요약"
echo "    file   : $(pwd)/$out"
echo "    size   : $(du -h "$out" | cut -f1)"
echo "    sha256 : $(sha256sum "$out" | cut -d' ' -f1)"
echo "    tables : $(zcat "$out" | grep -c 'CREATE TABLE')"
echo "    inserts: $(zcat "$out" | grep -c 'INSERT INTO')"
ok "추출 완료: $out  → 새 DB 로 전송 후 load-db.sh 로 적재."
echo "    전송 예: aws s3 cp $out s3://<bucket>/   (또는 scp/SSM)"
