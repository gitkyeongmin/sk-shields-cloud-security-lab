#!/usr/bin/env bash
# =============================================================================
# install-user.sh — 일반 user 인스턴스(attacker/bastion/admin) 역할 멱등 설치
#   사용:  sudo -E bash scripts/user/install-user.sh <attacker|bastion|admin>
#   공격/점검/관리에 필요한 CLI 도구만 설치. 서비스는 구성하지 않음.
# =============================================================================
. "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/common.sh"
require_root
load_env
ROLE="${1:-attacker}"

log "0) 공통 의존성 선검사 (깨끗한 AMI 대비)"
preflight curl jq "dig:bind-utils" git "envsubst:gettext" tar

case "$ROLE" in
  attacker)
    log "attacker 도구 (E2E 재현: curl/python3/nmap-ncat/libxml2)"
    preflight python3 "nc:nmap-ncat" "xmllint:libxml2"
    ok "attacker 준비 완료. E2E:  bash scripts/verify/verify-tiers.sh e2e"
    ;;
  bastion)
    log "bastion 도구 (운영/점프)"
    preflight "nc:nmap-ncat"; ensure_pkg awscli 2>/dev/null || warn "awscli 는 선택: 필요 시 수동 설치"
    ok "bastion 준비 완료."
    ;;
  admin)
    # 주의: adminpc-s1 은 Windows → scripts/user/install-admin-win.ps1 사용.
    log "admin(Linux) 도구 (관리: mysql client 등)"
    ensure_pkg mysql 2>/dev/null || ensure_pkg mysql-community-client 2>/dev/null || warn "mysql client 패키지 확인 필요"
    ok "admin 준비 완료. (Windows adminpc 는 install-admin-win.ps1)"
    ;;
  *)
    die "알 수 없는 역할: $ROLE (attacker|bastion|admin 중 하나)"
    ;;
esac
