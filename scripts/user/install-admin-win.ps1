<#
=============================================================================
  install-admin-win.ps1 — adminpc-s1 (Windows) 관리 워크스테이션 셋업 (멱등)
=============================================================================
  adminpc-s1 은 Windows 이며 lab 서비스(Apache/Tomcat/MySQL)를 "구동하지 않는다".
  순수 관리/점프용이므로 lab-서비스 설치는 필요 없고, 운영자 도구만 보장한다.
  (git · AWS CLI · Session Manager plugin · MySQL client[선택])

  실행(관리자 PowerShell):
    Set-ExecutionPolicy -Scope Process Bypass -Force
    powershell -ExecutionPolicy Bypass -File scripts\user\install-admin-win.ps1

  이미 설치된 도구는 건너뛴다(winget 존재 가정; 없으면 수동 설치 안내 출력).
=============================================================================
#>
[CmdletBinding()] param([switch]$IncludeMysqlClient)
$ErrorActionPreference = 'Stop'
function Info($m){ Write-Host "[*] $m" -ForegroundColor Cyan }
function Ok($m){ Write-Host "[OK] $m" -ForegroundColor Green }
function Warn($m){ Write-Host "[!] $m" -ForegroundColor Yellow }

# 관리자 권한 확인
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Warn "관리자 권한 PowerShell 에서 실행하세요."; }

$haveWinget = [bool](Get-Command winget -ErrorAction SilentlyContinue)
if (-not $haveWinget) { Warn "winget 이 없습니다. 아래 도구를 수동 설치하세요: Git, AWS CLI, Session Manager plugin." }

function Ensure-Tool {
  param([string]$Cmd, [string]$WingetId, [string]$Label)
  if (Get-Command $Cmd -ErrorAction SilentlyContinue) { Ok "이미 설치됨: $Label ($Cmd)"; return }
  if ($haveWinget) {
    Info "설치: $Label  (winget $WingetId)"
    winget install --id $WingetId -e --accept-source-agreements --accept-package-agreements --silent
    if (Get-Command $Cmd -ErrorAction SilentlyContinue) { Ok "설치 완료: $Label" } else { Warn "설치 후 PATH 미반영일 수 있음 — 새 세션에서 확인: $Cmd" }
  } else {
    Warn "미설치(winget 없음): $Label → 수동 설치 필요"
  }
}

Info "adminpc-s1 운영자 도구 선검사/설치 (멱등)"
Ensure-Tool -Cmd git                    -WingetId Git.Git                      -Label "Git"
Ensure-Tool -Cmd aws                    -WingetId Amazon.AWSCLI               -Label "AWS CLI"
Ensure-Tool -Cmd session-manager-plugin -WingetId Amazon.SessionManagerPlugin -Label "SSM Session Manager plugin"
if ($IncludeMysqlClient) {
  Ensure-Tool -Cmd mysql -WingetId Oracle.MySQLShell -Label "MySQL Shell(client)"
}

Write-Host ""
Info "요약 (설치 버전)"
foreach ($c in 'git','aws','session-manager-plugin') {
  $p = Get-Command $c -ErrorAction SilentlyContinue
  if ($p) { try { "{0,-26} {1}" -f $c, ((& $c --version) 2>&1 | Select-Object -First 1) } catch { "$c present" } } else { "$c : (미설치)" }
}
Ok  "adminpc-s1 준비 완료. (lab 서비스 설치 없음 — 관리/점프 전용)"
Write-Host "   다음: Session Manager 로 web/was/db/attacker 에 접속하거나, 이 PC에서 git pull 로 문서/스크립트 확인."
