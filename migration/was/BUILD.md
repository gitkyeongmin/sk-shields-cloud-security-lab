# 8082 소스에서 다시 빌드하는 경우

기존 WAR 바이너리와 배포 매니페스트를 확보하지 못했을 때 사용할 **별도 재빌드 경로**다. 원래 서버에서 추출한 WAR와 파일 구성·해시가 달라질 수 있다. 소스는 Tomcat 9용 javax.servlet을 사용한다.

RHEL/Linux의 JDK 17 환경에서 `bash tools/build-8082.sh /usr/share/java/tomcat-servlet-api.jar /실제/경로/mysql-connector-j.jar ./a01-upload-rebuilt.war`로 빌드한다. 세 번째 인자는 기존 파일이 없는 새 출력 경로다. 네 번째 인자로 해당 포트의 문서 목록 HTML을 주면 WAR에 함께 담는다. 그렇지 않은 경우 목록 화면은 기존 Apache 정적 파일 또는 확보한 원본을 사용한다. 웹 리소스가 Apache에서 제공되는 환경에서는 기존의 DocumentRoot/Alias 매핑을 우선 확인한다.

공통 4개 클래스, 보안 업로드·내부 조회 2개 클래스를 한 번에 컴파일한다. 실제 코드에 정의된 중첩 클래스는 javac가 함께 생성한다. WAS 서블릿 API JAR는 Tomcat이 제공하고 앱 전용 WEB-INF/lib에는 지정한 MySQL Connector/J를 넣는다. 소스의 @WebServlet으로 매핑되는 앱이며, 기존 web.xml이 세션과 쿠키 동작을 추가 설정했는지는 기준 WAR와 대조한다. 이 빌드 도구는 기존 web.xml, Context Valve, 서비스 설정, OS 권한, DB 비밀을 자동 복원하지 않는다.

기존 운영 검증은 과거 배포본에 대한 것이다. 이 ZIP에서 재빌드한 WAR 또는 새 서브넷에서의 동작은 별도로 검증한다.

