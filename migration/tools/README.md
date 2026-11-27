# 호스트 및 AWS 구성 조회

collect-migration-state.ps1을 AWS CLI 인증이 된 Windows PC에서 실행한다. 기본값은 서울 리전 default 프로필, 기존의 Web/WAS Name 태그다. 필요 시 -Profile, -Region, -WebName, -WasName, -OutDir를 지정한다. 각 이름에 실행 중인 인스턴스가 정확히 하나일 때 진행한다.

EC2 Describe*로 VPC·서브넷·SG·라우팅·NACL·볼륨 매핑을 조회한다. SSM SendCommand로 기존 인스턴스에 읽기 전용 조사 명령을 보내며, SSM Agent와 python3가 필요하다. 서비스 변경과 재시작은 하지 않는다. 계정에 Run Command 권한이 없으면 기존 Session Manager 셸에서 별도 파일 collect-host.py를 Web에는 `python3 collect-host.py web`, WAS에는 `python3 collect-host.py was`로 실행하여 JSON을 얻을 수 있다. 이 방법은 AWS 제어 평면 정보는 수집하지 않는다.

PC 출력은 migration-live/UTC시각/ 아래에 생긴다. 호스트 메타데이터에는 파일명·실제 경로·UID/GID·모드, 공개 가능한 파일의 해시, 활성 가상 호스트 및 지정한 Apache 파일의 라우팅 지시어 발췌가 있다. 설정 해시는 전체 원본 기준이지만 라우팅 발췌는 주석·미인식 항목을 생략한다. WAS의 DB 비밀 파일은 본문과 해시를 모두 수집하지 않는다. 업로드 디렉터리는 바로 아래 일반 파일의 개수와 총 크기만 합산한다. WAR는 클래스·라이브러리 이름과 파일 지문만 조사한다. 로그인 세션을 사용하지 않는다.

