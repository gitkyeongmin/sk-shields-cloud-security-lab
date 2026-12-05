-- =============================================================================
-- database/schema.sql — agency_db 구조(테이블만). 기존 db-s1 에서 추출한 정확한 DDL.
-- install-db.sh 가 테이블 단위 GRANT "전에" 적재한다(테이블 없으면 GRANT 1146 발생).
-- 데이터는 seed.sql(최소) 또는 load-db.sh(전체 덤프)로.
-- FK: projects.user_id→users, documents.project_id→projects, documents.user_id→users
-- =============================================================================
SET FOREIGN_KEY_CHECKS=0;

CREATE TABLE IF NOT EXISTS `users` (
  `user_id` int NOT NULL AUTO_INCREMENT COMMENT '사용자 고유 ID',
  `username` varchar(50) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '로그인 계정 ID',
  `password` varchar(255) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '비밀번호',
  `full_name` varchar(50) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '담당자 성명',
  `role` enum('PARTNER','ADMIN') COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'PARTNER' COMMENT '권한 구분',
  `email` varchar(100) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '이메일 주소',
  PRIMARY KEY (`user_id`),
  UNIQUE KEY `username` (`username`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `projects` (
  `project_id` int NOT NULL AUTO_INCREMENT COMMENT '사업 고유 ID',
  `project_code` varchar(30) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '공공사업 관리번호',
  `project_name` varchar(150) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '사업명',
  `budget` bigint NOT NULL COMMENT '배정 예산 (원)',
  `user_id` int NOT NULL COMMENT '기관 담당 관리자 ID',
  PRIMARY KEY (`project_id`),
  UNIQUE KEY `project_code` (`project_code`),
  KEY `fk_projects_user` (`user_id`),
  CONSTRAINT `fk_projects_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`user_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `documents` (
  `doc_id` int NOT NULL AUTO_INCREMENT COMMENT '문서 고유 ID',
  `project_id` int NOT NULL COMMENT '대상 사업 ID',
  `user_id` int NOT NULL COMMENT '제출자(협력업체) ID',
  `file_name` varchar(255) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '업로드된 원본 XML 파일명',
  `file_path` varchar(500) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '서버 내 XML 저장 경로',
  `uploaded_at` timestamp NULL DEFAULT CURRENT_TIMESTAMP COMMENT '문서 제출일시',
  `status` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'SUBMITTED' COMMENT '문서 처리 상태',
  PRIMARY KEY (`doc_id`),
  KEY `fk_documents_project` (`project_id`),
  KEY `fk_documents_user` (`user_id`),
  CONSTRAINT `fk_documents_project` FOREIGN KEY (`project_id`) REFERENCES `projects` (`project_id`),
  CONSTRAINT `fk_documents_user` FOREIGN KEY (`user_id`) REFERENCES `users` (`user_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

SET FOREIGN_KEY_CHECKS=1;
