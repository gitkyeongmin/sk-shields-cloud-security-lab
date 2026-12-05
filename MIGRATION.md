# SK Shields Cloud Security Lab — 신규 AWS 계정/환경 이관 가이드

기존 환경(이관·검증 완료 전까지 **중단 없이** 참고/데이터 추출 원본으로만 사용)을 다른 AWS
계정의 새 VPC로 옮기기 위한 설계와 실행 절차. 각 instance 는 **자기 역할 파일만 sparse-checkout**
→ **멱등 install 스크립트 실행** → **검증** 순서로 동일하게 동작시킨다.

모든 환경 의존 값은 코드에서 분리되어 [.env](.env.example) 하나로 주입된다.

---

## 0. 인스턴스별 1-복붙 Quick Start

각 instance 에 SSM(또는 RDP)로 접속한 **직후 한 번 붙여넣기** → `.env` 값만 채우고 install 한 줄 재실행.
**기동 순서: db → was → web → attacker/bastion.** (하위 계층이 먼저 떠 있어야 상위 프록시/연결이 정상)

> private repo 인증: clone URL 을 PAT (`https://<USER>:<PAT>@github.com/...`) 로 바꾸거나,
> Deploy Key 사용 시 `GIT_SSH_COMMAND='ssh -i ~/.ssh/diaglab_deploy -o IdentitiesOnly=yes' git clone git@github.com:gitkyeongmin/sk-shields-cloud-security-lab.git`.

### 0-A. 환경변수 한 번만 입력 → 전 인스턴스 공유 (권장)
`.env` 를 인스턴스마다 치지 말고, 한 번 채워 S3(또는 SSM)에 올려두고 각 인스턴스가 받아온다.
```bash
# (최초 1회) 로컬 또는 아무 인스턴스에서. 버킷은 "퍼블릭 차단" 상태로 미리 생성해 둔다.
cp .env.example .env && vi .env                       # 값은 여기서 한 번만 입력
bash scripts/env-sync.sh push s3://<YOUR_BUCKET>/diaglab/.env
```
그 뒤 **각 인스턴스는 접속 후 export 한 줄**만 두면, 아래 블록의 `.env` 단계가 자동으로 받아온다:
```bash
export ENV_S3_URI=s3://<YOUR_BUCKET>/diaglab/.env     # 6개 인스턴스 모두 동일한 한 줄
```
- SSM 방식: `bash scripts/env-sync.sh push ssm:/diaglab/env` / 각 인스턴스 `export ENV_S3_URI=ssm:/diaglab/env`.
- IAM: 올리는 주체 `s3:PutObject`, **각 인스턴스 역할에 그 버킷/키 `s3:GetObject`**(SSM 이면 `ssm:GetParameter`+`kms:Decrypt`). 버킷은 퍼블릭 차단 유지, 받은 `.env` 는 0600.
- `ENV_S3_URI` 를 안 두면 블록은 자동으로 `.env.example` 복사로 폴백한다(기존 방식).

**① db-s1**
```bash
command -v git >/dev/null || sudo dnf install -y git
cd /tmp && rm -rf sk-lab && git clone --filter=blob:none --no-checkout https://github.com/gitkyeongmin/sk-shields-cloud-security-lab.git sk-lab && cd sk-lab
git sparse-checkout init --cone && git sparse-checkout set scripts/db database && git checkout main
bash scripts/env-sync.sh pull "${ENV_S3_URI:-}" 2>/dev/null || cp .env.example .env   # .env 공유(0-A) 또는 템플릿
echo "① vi .env (DB_NAME/APP_DB_USER/APP_DB_PASSWORD/APP_DB_ALLOWED_HOST) → ② 아래 두 줄 실행"
# vi .env   ; 그 다음:
sudo -E bash scripts/db/install-db.sh
# (기존 DB 덤프가 있으면)  sudo -E FORCE=1 bash scripts/db/load-db.sh dump-agency_db-*.sql.gz
```

**② was-s1**
```bash
command -v git >/dev/null || sudo dnf install -y git
cd /tmp && rm -rf sk-lab && git clone --filter=blob:none --no-checkout https://github.com/gitkyeongmin/sk-shields-cloud-security-lab.git sk-lab && cd sk-lab
git sparse-checkout init --cone && git sparse-checkout set scripts/was migration/was migration/tools migration/examples && git checkout main
bash scripts/env-sync.sh pull "${ENV_S3_URI:-}" 2>/dev/null || cp .env.example .env   # .env 공유(0-A) 또는 템플릿
echo "vi .env (DB_HOST/APP_DB_PASSWORD/CONNECTOR_JAR_URL 등) 후 아래 실행"
# vi .env   ; 그 다음:
sudo -E bash scripts/was/install-was.sh
```

**③ web-s1**
```bash
command -v git >/dev/null || sudo dnf install -y git
cd /tmp && rm -rf sk-lab && git clone --filter=blob:none --no-checkout https://github.com/gitkyeongmin/sk-shields-cloud-security-lab.git sk-lab && cd sk-lab
git sparse-checkout init --cone && git sparse-checkout set scripts/web migration/web && git checkout main
bash scripts/env-sync.sh pull "${ENV_S3_URI:-}" 2>/dev/null || cp .env.example .env   # .env 공유(0-A) 또는 템플릿
echo "vi .env (WEB_PRIVATE_IP/WAS_PRIVATE_IP/포트) 후 아래 실행"
# vi .env   ; 그 다음:
sudo -E bash scripts/web/install-web.sh
```

**④ attacker-s1**
```bash
command -v git >/dev/null || sudo dnf install -y git
cd /tmp && rm -rf sk-lab && git clone --filter=blob:none --no-checkout https://github.com/gitkyeongmin/sk-shields-cloud-security-lab.git sk-lab && cd sk-lab
git sparse-checkout init --cone && git sparse-checkout set scripts/user scripts/verify migration/examples && git checkout main
bash scripts/env-sync.sh pull "${ENV_S3_URI:-}" 2>/dev/null || cp .env.example .env   # .env 공유(0-A) 또는 템플릿
sudo -E bash scripts/user/install-user.sh attacker
# vi .env (WEB_PRIVATE_IP/LAB_TEST_USER/LAB_TEST_PASSWORD) 후 E2E:
bash scripts/verify/verify-tiers.sh e2e
```

**⑤ bastion**
```bash
command -v git >/dev/null || sudo dnf install -y git
cd /tmp && rm -rf sk-lab && git clone --filter=blob:none --no-checkout https://github.com/gitkyeongmin/sk-shields-cloud-security-lab.git sk-lab && cd sk-lab
git sparse-checkout init --cone && git sparse-checkout set scripts/user scripts/verify && git checkout main
bash scripts/env-sync.sh pull "${ENV_S3_URI:-}" 2>/dev/null || cp .env.example .env   # .env 공유(0-A) 또는 템플릿
sudo -E bash scripts/user/install-user.sh bastion
```

**⑥ adminpc-s1 (Windows PowerShell, 관리자)**
```powershell
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { winget install --id Git.Git -e --silent }
cd $env:TEMP; if (Test-Path sk-lab) { Remove-Item -Recurse -Force sk-lab }
git clone --filter=blob:none --no-checkout https://github.com/gitkyeongmin/sk-shields-cloud-security-lab.git sk-lab; cd sk-lab
git sparse-checkout init --cone; git sparse-checkout set scripts/user; git checkout main
powershell -ExecutionPolicy Bypass -File scripts\user\install-admin-win.ps1
# adminpc 는 lab 서비스 미구동(관리/점프 전용). 운영자 도구(git/AWS CLI/SSM plugin)만 보장.
```

---

## 1. 인스턴스 역할·책임과 AWS 선행 조건

### 1.1 역할 분류
| 역할 | 인스턴스 | 책임 | OS / Runtime |
| --- | --- | --- | --- |
| **web** | diaglab-ec2-web-s1 | Apache reverse proxy(:80 /app, :8081 /a01-vuln, :8082 /a01-upload) + 정적 UI | RHEL 9.8, httpd 2.4.62, mod_proxy/proxy_http |
| **was** | diaglab-ec2-was-s1 | Tomcat 9 애플리케이션(로그인·업로드·미리보기·내부API), WAR 빌드/배포, DB 연결 | RHEL 9.8, OpenJDK 17.0.21, Tomcat 9.x(javax.servlet), Connector/J 26.10.0 |
| **db** | diaglab-ec2-db-s1 | MySQL(agency_db: users/projects/documents), 앱 계정 최소권한/SSL | RHEL 9.8, MySQL 8.4.11 |
| **user** | attacker-s1 / bastion / adminpc-s1 | 실습·점프·관리용 CLI (브라우저/서비스 없음) | RHEL 9.8, curl/python3 등 |

### 1.2 네트워크 (기존과 동일 구조 권장)
VPC `10.0.0.0/16` — 서브넷: mgmt `10.0.0.0/24`, attacker `10.0.11.0/24`, web `10.0.21.0/24`,
was `10.0.31.0/24`, db `10.0.41.0/24`. (주소는 `.env` 로 치환)

### 1.3 Security Group (체인형, IP 아닌 SG 참조)
| SG | Inbound | Outbound |
| --- | --- | --- |
| attacker-sg | (SSM만) | → web-sg : 80,8081,8082 |
| web-sg | ← attacker-sg : 80,8081,8082 | → was-sg : 8080 |
| was-sg | ← web-sg : 8080 | → db-sg : 3306 |
| db-sg | ← was-sg : 3306 | — |
| 공통 | — | → 443 (SSM/S3 VPC 엔드포인트) |

### 1.4 IAM / SSM / S3
- 각 EC2 instance role: **`AmazonSSMManagedInstanceCore`** (SSH 없이 SSM 접속).
- DB 덤프 전송에 S3 사용 시: 해당 버킷 `s3:GetObject/PutObject` 권한 + **S3 Gateway 엔드포인트**.
- SSM 인터페이스 엔드포인트 3종: `ssm`, `ssmmessages`, `ec2messages` (프라이빗 서브넷 필수).

### 1.5 EC2 메타데이터(IMDS)
- 기본 **IMDSv2 required**(`HttpTokens=required`) 유지 = 보안 권장. 현재 랩의 SSRF 체인은
  내부 API(127.0.0.1:8080) 대상이라 **IMDS 불필요**.
- SSRF→메타데이터(169.254.169.254) 탈취까지 시연하려면 was 인스턴스만 `HttpTokens=optional`
  (IMDSv1 허용)로 변경: `.env` 의 `IMDS_HTTP_TOKENS=optional` + `aws ec2 modify-instance-metadata-options`.

### 1.6 애플리케이션 버전 고정
httpd 2.4.62 · OpenJDK 17.0.21 · Tomcat 9.x(+tomcat-servlet-4.0-api) · MySQL 8.4.11 ·
mysql-connector-j 26.10.0. (스크립트가 `.env` 값으로 설치/검증)

---

## 2. 역할별 파일 분리 & git sparse-checkout

### 2.1 디렉터리 구조 (변경 후)
```
scripts/
  common.sh                 # 공통 라이브러리(.env 로드/멱등/envsubst)
  web/   install-web.sh  templates/{reverse-proxy,xml-secure-8081,a01-demo-8082}.conf.tmpl
  was/   install-was.sh  templates/diaglab-db.properties.tmpl
  db/    install-db.sh  extract-db.sh  load-db.sh
  user/  install-user.sh
  verify/ verify-tiers.sh  e2e-checklist.md
.env.example                # 환경변수 템플릿(비밀값 제외)
MIGRATION.md                # 본 문서
migration/ , database/      # 기존 소스/스키마(역할별로 일부만 체크아웃)
```
(기존 트리에 `scripts/`, `.env.example`, `MIGRATION.md` 추가. 기존 `migration/`·`database/`·`evidence/` 는 유지.)

### 2.2 역할별 sparse-checkout (cone 모드 — 상위 디렉터리의 공통 파일 자동 포함)
```bash
command -v git >/dev/null || sudo dnf install -y git   # 신규 인스턴스엔 git 미설치 → 부트스트랩 설치
REPO=https://github.com/gitkyeongmin/sk-shields-cloud-security-lab.git
git clone --filter=blob:none --no-checkout "$REPO" && cd sk-shields-cloud-security-lab
git sparse-checkout init --cone

# web 역할
git sparse-checkout set scripts/web migration/web
# was 역할
git sparse-checkout set scripts/was migration/was migration/tools migration/examples
# db 역할
git sparse-checkout set scripts/db database
# user 역할(attacker/bastion/admin)
git sparse-checkout set scripts/user scripts/verify migration/examples

git checkout main    # 선택한 cone + 루트 파일(common.sh, .env.example, MIGRATION.md) 체크아웃
```
> cone 모드는 지정 디렉터리(재귀) + 그 조상 디렉터리의 **직속 파일**(= `scripts/common.sh`, 루트 `.env.example`)을 함께 가져온다.

### 2.3 private repository 인 경우
```bash
# (A) PAT
git clone --filter=blob:none --no-checkout https://<USER>:<PAT>@github.com/gitkyeongmin/sk-shields-cloud-security-lab.git
# (B) Deploy Key (읽기 전용 SSH 키를 repo Settings > Deploy keys 에 등록)
GIT_SSH_COMMAND='ssh -i ~/.ssh/diaglab_deploy -o IdentitiesOnly=yes' \
  git clone --filter=blob:none --no-checkout git@github.com:gitkyeongmin/sk-shields-cloud-security-lab.git
```

---

## 3. 역할별 install 스크립트 & 실행 순서

> 각 instance 에 **SSM Session Manager** 로 접속 → sparse-checkout → `.env` 작성 → 실행.
> 모든 스크립트는 멱등(재실행 안전). `sudo -E` 로 실행해야 `.env` 환경이 유지된다.

**기동 순서: db → was → web → user** (하위 계층이 먼저 떠 있어야 상위가 정상).

```bash
# 공통(각 instance 접속 직후) — 신규 인스턴스는 git 이 없으므로 먼저 설치
sudo dnf install -y git
cd /tmp && git clone ... && cd sk-shields-cloud-security-lab && git sparse-checkout ...  # (2.2)
cp .env.example .env && vi .env         # 환경값/비밀값 입력

# [db]   sudo -E bash scripts/db/install-db.sh
#        (기존 DB에서 뽑은 덤프 적재) sudo -E bash scripts/db/load-db.sh dump-agency_db-*.sql.gz
# [was]  sudo -E bash scripts/was/install-was.sh      # JDK/Tomcat, WAR 빌드·배포, db.properties
# [web]  sudo -E bash scripts/web/install-web.sh      # Apache vhost 렌더, UI 배치, reload
# [user] sudo -E bash scripts/user/install-user.sh attacker
```
- 취약점 동일 재현: `install-was.sh` 가 저장소 소스에서 `build-8081.sh`(a01-vuln.war)·`build-8082.sh`
  (a01-upload.war)·app.war 를 `javac --release 17` 로 빌드해 `/var/lib/tomcat/webapps` 에 배치.
- 버전 고정은 `.env`(HTTPD_PKG/JDK_PKG/TOMCAT_PKG/MYSQL_VERSION/CONNECTOR_JAR_*)로 제어.

---

## 4. 환경변수 분리 (하드코딩 점검)

### 4.1 분리 대상 (코드/설정 → `.env` + 템플릿)
| 항목 | 기존 하드코딩 위치 | 분리 방식 |
| --- | --- | --- |
| WAS 사설 IP, 포트 | Apache vhost `ProxyPass http://10.0.31.203:8080/...` | `scripts/web/templates/*.conf.tmpl` ← `${WAS_PRIVATE_IP}:${WAS_HTTP_PORT}` |
| WEB 사설 IP, 8081/8082 | `Listen 10.0.21.98:8081`, VirtualHost | `${WEB_PRIVATE_IP}:${WEB_8081_PORT}/${WEB_8082_PORT}` |
| DB endpoint/port/name/SSL | `/etc/tomcat/diaglab-db.properties` | `scripts/was/templates/diaglab-db.properties.tmpl` ← `${DB_HOST}...` |
| 앱 DB 계정/비번 | db.properties, grants SQL | `${APP_DB_USER}`, `${APP_DB_PASSWORD}` (비번은 `.env` 만) |
| MySQL 허용 host | `'WasToDb'@'10.0.31.203'` | `${APP_DB_ALLOWED_HOST}` |
| 컨텍스트 경로 | /app, /a01-vuln, /a01-upload | `${APP_CONTEXT}/${VULN_CONTEXT}/${SECURE_CONTEXT}` |

> 주입 방식: `common.sh` 의 `render_tmpl` 가 **envsubst 로 명시된 변수만** 치환(Apache `$1`
> 역참조 보호). WAS 주소 등은 코드에 남지 않는다.

### 4.2 비밀정보 비커밋
- `.gitignore` 가 이미 `.env`, `.env.*`(단 `.env.example` 허용), `diaglab-db.properties`, `*.war`,
  `*.key/*.pem`, 그리고 본 킷의 `*.rendered`, `dump-*.sql.gz` 를 제외.
- 커밋 전 점검: `git status` 에 `.env`·`dump-*.sql.gz`·`*.properties` 가 안 보여야 정상.

---

## 5. 기존 DB 데이터 & 실습 리소스 이관

### 5.1 DB (무중단 추출 → 신규 적재)
```bash
# [기존 db-s1] 무중단 스냅샷 추출 (--single-transaction, 운영 lock 없음)
sudo -E bash scripts/db/extract-db.sh          # → dump-agency_db-<ts>.sql.gz (+sha256)

# 전송 (S3 권장)
aws s3 cp dump-agency_db-*.sql.gz s3://<bucket>/migrate/

# [신규 db-s1] 적재
aws s3 cp s3://<bucket>/migrate/dump-agency_db-*.sql.gz .
sudo -E bash scripts/db/install-db.sh                       # 스키마 외 계정/권한/DB 생성
sudo -E FORCE=1 bash scripts/db/load-db.sh dump-agency_db-*.sql.gz
```
- 덤프에는 `mysql.user` 계정이 포함되지 않음 → 앱 계정/권한은 `install-db.sh` 가 재구성(최소권한 유지).
- 증분 스키마(상태 컬럼 등)는 `database/documents/*.sql` 로 추가 적용 가능.

### 5.2 업로드 파일 & 정적 리소스
```bash
# [기존 was-s1] 업로드 원본 묶기
sudo tar czf /tmp/uploads.tgz -C /var/lib/tomcat/diaglab uploads
aws s3 cp /tmp/uploads.tgz s3://<bucket>/migrate/
# [신규 was-s1] 복원 (install-was.sh 로 디렉터리 생성 후)
aws s3 cp s3://<bucket>/migrate/uploads.tgz /tmp/
sudo tar xzf /tmp/uploads.tgz -C /var/lib/tomcat/diaglab
sudo chown -R tomcat:tomcat /var/lib/tomcat/diaglab/uploads && sudo restorecon -Rv /var/lib/tomcat/diaglab
```
- XML payload·설정 등 정적 리소스는 모두 git(`migration/examples/`, `scripts/*/templates/`)에 있어 sparse-checkout 로 이관됨.

---

## 6. 계층별 통신 & 동작 검증
```bash
bash scripts/verify/verify-tiers.sh db     # (db-s1)
bash scripts/verify/verify-tiers.sh was    # (was-s1)
bash scripts/verify/verify-tiers.sh web    # (web-s1)
bash scripts/verify/verify-tiers.sh e2e    # (attacker-s1)
```
최종 합격 기준과 3-tier 로그 상관은 [scripts/verify/e2e-checklist.md](scripts/verify/e2e-checklist.md) 참조.
요약: 내부 API 외부 403 · 로그인 200 · 악성 업로드 201 · 미리보기에서 타 사용자 project_id=1
(project_code=PRJ-2026-001) **in-band 반사** · file:// 400 · 8082 400.

---

## 부록. 기존 환경 좌표(참고, 신규에서 `.env` 로 교체)
web 10.0.21.98 · was 10.0.31.203 · db 10.0.41.83 · attacker 10.0.11.169 ·
앱계정 `WasToDb`(SELECT users/projects, SELECT+INSERT documents, REQUIRE SSL) · DB `agency_db`.
