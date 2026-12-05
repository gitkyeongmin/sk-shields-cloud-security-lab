#!/usr/bin/env bash
# =============================================================================
# scripts/common.sh — 역할별 install 스크립트 공통 라이브러리
# source 전용. 단독 실행하지 않는다.
#   . "$(dirname "$0")/../common.sh"   또는   . scripts/common.sh
# =============================================================================
set -Eeuo pipefail

# ---- 로그 ----
log()  { printf '\033[1;34m[*]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[OK]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m[X]\033[0m %s\n' "$*" >&2; exit 1; }

# ---- 루트 요구 ----
require_root() {
  if [ "$(id -u)" -ne 0 ]; then
    die "root 권한이 필요합니다. 'sudo -E bash $0' 로 실행하세요 (-E: .env 환경 유지)."
  fi
}

# ---- .env 로드 ----
# 우선순위: $ENV_FILE > 리포 루트 .env
load_env() {
  local repo_root env_file
  repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  env_file="${ENV_FILE:-$repo_root/.env}"
  [ -f "$env_file" ] || die ".env 파일이 없습니다: $env_file  (cp .env.example .env 후 값 입력)"
  # KEY=VALUE 안전 로드 (주석/빈줄 무시)
  set -a
  # shellcheck disable=SC1090
  . "$env_file"
  set +a
  ok ".env 로드: $env_file"
}

# ---- 필수 변수 확인 ----
require_vars() {
  local v missing=0
  for v in "$@"; do
    if [ -z "${!v:-}" ]; then warn "환경변수 미설정: $v"; missing=1; fi
    case "${!v:-}" in CHANGE_ME*) warn "환경변수 기본값 그대로임(교체 필요): $v"; missing=1;; esac
  done
  [ "$missing" -eq 0 ] || die "필수 환경변수를 .env 에 설정한 뒤 다시 실행하세요."
}

# ---- 멱등 패키지 설치 ----
ensure_pkg() {
  local p
  for p in "$@"; do
    if rpm -q "$p" >/dev/null 2>&1; then
      ok "패키지 이미 설치됨: $p"
    else
      log "패키지 설치: $p"; dnf install -y "$p"
    fi
  done
}

# ---- 멱등 디렉터리 ----
ensure_dir() { # ensure_dir <path> <owner> <group> <mode>
  local d="$1" owner="${2:-root}" group="${3:-root}" mode="${4:-0755}"
  [ -d "$d" ] || { log "디렉터리 생성: $d"; install -d -o "$owner" -g "$group" -m "$mode" "$d"; }
}

# ---- 템플릿 렌더(envsubst, 명시된 변수만 치환) ----
# render_tmpl <src.tmpl> <dest> <"VAR1 VAR2 ...">  (Apache $1 역참조 보호를 위해 변수 명시 필수)
render_tmpl() {
  local src="$1" dest="$2" vars="$3" shellfmt=""
  [ -f "$src" ] || die "템플릿 없음: $src"
  command -v envsubst >/dev/null 2>&1 || ensure_pkg gettext
  local v; for v in $vars; do shellfmt+="\${$v} "; done
  local tmp; tmp="$(mktemp)"
  envsubst "$shellfmt" < "$src" > "$tmp"
  if [ -f "$dest" ] && cmp -s "$tmp" "$dest"; then
    ok "변경 없음: $dest"; rm -f "$tmp"
  else
    install -m "${RENDER_MODE:-0644}" -o "${RENDER_OWNER:-root}" -g "${RENDER_GROUP:-root}" "$tmp" "$dest"
    rm -f "$tmp"; ok "렌더 완료: $dest"
  fi
}

# ---- 멱등 systemd enable+start ----
ensure_service() {
  local svc="$1"
  systemctl enable "$svc" >/dev/null 2>&1 || true
  if systemctl is-active --quiet "$svc"; then ok "서비스 실행 중: $svc";
  else log "서비스 기동: $svc"; systemctl start "$svc"; fi
}
reload_service() { systemctl reload "$1" 2>/dev/null || systemctl restart "$1"; }

# ---- 포트 리스닝 확인 ----
port_listening() { ss -ltn 2>/dev/null | grep -qE "[:.]$1 "; }

# ---- 의존성 선검사 (멱등): 누락 command 만 설치 ----
# 깨끗한 AMI 대비. spec = "command" 또는 "command:package".
#   preflight git "envsubst:gettext" tar unzip curl "nc:nmap-ncat"
# PREFLIGHT_DRY=1 이면 설치하지 않고 탐지만(비파괴 검증용).
preflight() {
  local spec cmd pkg; local -a missing=()
  for spec in "$@"; do
    cmd="${spec%%:*}"; pkg="${spec#*:}"; [ "$pkg" = "$spec" ] && pkg="$cmd"
    if command -v "$cmd" >/dev/null 2>&1; then ok "존재: $cmd"; else warn "누락: $cmd (패키지 $pkg)"; missing+=("$pkg"); fi
  done
  if [ "${#missing[@]}" -gt 0 ]; then
    if [ "${PREFLIGHT_DRY:-0}" = "1" ]; then
      warn "[DRY] 설치 생략. 설치 대상: ${missing[*]}"
    else
      log "누락 패키지 설치: ${missing[*]}"; dnf install -y "${missing[@]}"
    fi
  fi
}

# ---- 요구 버전 확인(경고만, 멱등) ----
# require_cmd_version <cmd> <grep-정규식> <버전확인 명령...>
#   require_cmd_version javac '17[.]' javac -version
require_cmd_version() {
  local cmd="$1" want="$2"; shift 2
  command -v "$cmd" >/dev/null 2>&1 || { warn "버전확인 불가(미설치): $cmd"; return 1; }
  local out; out="$("$@" 2>&1 | head -1)"
  if printf '%s' "$out" | grep -qE "$want"; then ok "버전 확인: $cmd → $out";
  else warn "버전 불일치 가능: $cmd (기대 ~$want) → $out"; fi
}

# 리포 루트 경로 (스크립트에서 소스 파일 참조용)
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export REPO_ROOT
