# 최종 E2E Verification 체크리스트 (신규 환경)

attacker → WEB(:8081 Apache) → WAS(:8080 /a01-vuln) → DB 전체 경로 기준. 각 항목은
`scripts/verify/verify-tiers.sh` 로 자동 확인하거나 아래 기대값과 대조한다.

## A. 계층 통신
| # | 위치 | 점검 | 기대 |
| - | --- | --- | --- |
| A1 | web | `verify-tiers.sh web` | 정적 UI 200, /a01-vuln/documents 401, /a01-vuln/internal 403, WAS:8080 TCP OK |
| A2 | was | `verify-tiers.sh was` | /app·/a01-vuln·/a01-upload /login 401, DB:3306 TCP OK, db.properties 정합 |
| A3 | db  | `verify-tiers.sh db`  | mysqld active, agency_db {users,projects,documents}, WasToDb 권한 = SELECT(users,projects)+SELECT,INSERT(documents), REQUIRE SSL |

## B. 취약점 시나리오 (attacker 관점, `verify-tiers.sh e2e`)
| # | 단계 | 기대 | 입증 |
| - | --- | --- | --- |
| B1 | WEB 내부 API 직접 호출 | **403** | 외부 직접 접근 차단(SSRF 필요성) |
| B2 | 로그인(labtester) | **200 LOGIN_OK**, Set-Cookie Path=/a01-vuln | 세션 발급 |
| B3 | 악성 XML 업로드 | **201/200 UPLOAD_OK**, doc_id | 업로드 시점 blind SSRF(원본 &xxe; 보존) |
| B4 | 미리보기(X-Document-Preview:1) | **200**, project_code=PRJ-...·project_name 반사 | in-band XXE→SSRF→A01 DB 유출 |

## C. 차단(패치) 대조
| # | 점검 | 기대 |
| - | --- | --- |
| C1 | file:// payload 업로드 | 400 (http 전용, 파일읽기 차단) |
| C2 | 8082 `/a01-upload/upload` 동일 악성 XML | 400 INVALID_XML (DOCTYPE 차단) |

## D. 교차 로그 (SSM Session Manager)
| # | 인스턴스 | 확인 |
| - | --- | --- |
| D1 | web | `/var/log/httpd/access_log` 에 attacker IP → internal 403, login/upload/preview 200 |
| D2 | was | `/var/log/tomcat/localhost_access_log.*.txt` 에 web IP 프록시 요청 + 127.0.0.1 SSRF 2건(업로드·미리보기) |
| D3 | db  | documents 에 labtester 업로드 행, projects project_id=1 소유자(user_id=2) 불일치 → A01 |

> OWASP 매핑: XXE(CWE-611) → SSRF(CWE-918) → 인가 우회 A01(CWE-862/639) → 정보노출(CWE-200). A02(보안설정 오류)는 WEB 내부경로 노출/차단 대조로 확인.
