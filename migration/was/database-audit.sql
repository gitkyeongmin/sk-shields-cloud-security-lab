-- MySQL 8.4. Read-only inventory for an authorized database administrator.
-- Replace the old host below when verifying the newly provisioned WAS account.
SHOW GRANTS FOR 'WasToDb'@'10.0.31.203';
SELECT User, Host, ssl_type FROM mysql.user WHERE User = 'WasToDb';
SHOW CREATE TABLE agency_db.users;
SHOW CREATE TABLE agency_db.projects;
SHOW CREATE TABLE agency_db.documents;
SELECT COUNT(*) AS users_count FROM agency_db.users;
SELECT COUNT(*) AS projects_count FROM agency_db.projects;
SELECT status, COUNT(*) AS documents_count FROM agency_db.documents GROUP BY status;
-- To check encryption on an actual WAS JDBC connection, run these in that same connection.
-- SHOW SESSION STATUS LIKE 'Ssl_version';
-- SHOW SESSION STATUS LIKE 'Ssl_cipher';

