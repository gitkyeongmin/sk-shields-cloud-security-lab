#!/usr/bin/env bash
# =============================================================================
# env-sync.sh — 채운 .env 를 "한 번만" 올려두고 모든 인스턴스가 동일하게 받아쓴다.
#   저장소: S3(기본) 또는 SSM Parameter Store.  (.env 로드 불필요: 단독 동작)
#
# 사용:
#   # (최초 1회) 로컬/한 인스턴스에서 .env 를 채운 뒤 올리기
#   bash scripts/env-sync.sh push s3://<bucket>/diaglab/.env
#   # (각 인스턴스) 받아오기 — 하나하나 타이핑 불필요
#   bash scripts/env-sync.sh pull s3://<bucket>/diaglab/.env
#
#   SSM Parameter Store 를 쓰려면 TARGET 을 ssm:/diaglab/env 형태로:
#   bash scripts/env-sync.sh push ssm:/diaglab/env
#   bash scripts/env-sync.sh pull ssm:/diaglab/env
#
# 권한(신규 환경): 올리는 쪽은 s3:PutObject(또는 ssm:PutParameter),
#   각 인스턴스 역할은 s3:GetObject(해당 버킷/키) 또는 ssm:GetParameter(+kms:Decrypt).
# 주의: .env 는 비밀을 포함하므로 버킷은 비공개(기본 차단)로 두고, 받은 .env 는 0600.
# =============================================================================
set -euo pipefail
MODE="${1:-}"
TARGET="${2:-${ENV_S3_URI:-${ENV_SSM_NAME:-}}}"
ENVFILE="${ENV_FILE:-.env}"
usage(){ echo "usage: env-sync.sh push|pull <s3://bucket/key | ssm:/param/name>" >&2; exit 2; }
[ -n "$MODE" ] && [ -n "$TARGET" ] || usage
command -v aws >/dev/null 2>&1 || { echo "aws CLI 필요" >&2; exit 1; }

case "$TARGET" in
  s3://*)
    case "$MODE" in
      push) [ -f "$ENVFILE" ] || { echo "$ENVFILE 없음 — 먼저 cp .env.example .env 후 값 입력" >&2; exit 1; }
            aws s3 cp "$ENVFILE" "$TARGET" --sse AES256 >/dev/null && echo "[OK] push: $ENVFILE -> $TARGET" ;;
      pull) aws s3 cp "$TARGET" "$ENVFILE" >/dev/null && chmod 600 "$ENVFILE" && echo "[OK] pull: $TARGET -> $ENVFILE (0600)" ;;
      *) usage ;;
    esac ;;
  ssm:*)
    name="${TARGET#ssm:}"
    case "$MODE" in
      push) [ -f "$ENVFILE" ] || { echo "$ENVFILE 없음" >&2; exit 1; }
            aws ssm put-parameter --name "$name" --type SecureString --overwrite --value "file://$ENVFILE" >/dev/null && echo "[OK] push: $ENVFILE -> SSM $name" ;;
      pull) aws ssm get-parameter --name "$name" --with-decryption --query Parameter.Value --output text > "$ENVFILE" && chmod 600 "$ENVFILE" && echo "[OK] pull: SSM $name -> $ENVFILE (0600)" ;;
      *) usage ;;
    esac ;;
  *) echo "TARGET 은 s3://... 또는 ssm:/name 형식이어야 합니다" >&2; exit 2 ;;
esac
