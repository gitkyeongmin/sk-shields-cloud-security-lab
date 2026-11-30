#!/usr/bin/env bash
# LAB-ONLY: build the intentionally vulnerable "8081" app (deployed as the
# a01-vuln context) used for the XXE -> SSRF -> A01 Before/After demonstration.
# Like build-8082.sh, this NEVER installs a WAR or restarts Tomcat; it only
# produces an offline WAR artifact. Do not deploy outside the isolated lab.
set -euo pipefail
if [[ $# -lt 3 || $# -gt 4 ]]; then
  echo 'Usage: bash tools/build-8081.sh SERVLET_API_JAR MYSQL_CONNECTOR_JAR NEW_OUTPUT_WAR [UPLOAD_HTML]' >&2
  exit 2
fi
root=$(cd -- "$(dirname -- "$0")/.." && pwd)
api=$1
driver=$2
out=$3
for jarfile in "$api" "$driver"; do
  [[ -f "$jarfile" ]] || { echo "Missing JAR: $jarfile" >&2; exit 2; }
done
if [[ -e "$out" || -L "$out" ]]; then
  echo 'Choose a new output filename to avoid overwriting an existing WAR.' >&2; exit 2
fi
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
src="$stage/src/lab"
app="$stage/webapp"
mkdir -p "$src" "$app/WEB-INF/classes" "$app/WEB-INF/lib"

# Shared classes (unchanged): DB access, login, document list, password hashing.
cp -- "$root/was/shared/src/lab/Db.java" \
      "$root/was/shared/src/lab/LoginServlet.java" \
      "$root/was/shared/src/lab/DocumentsServlet.java" \
      "$root/was/shared/src/lab/PasswordHasher.java" "$src/"

# Vulnerable servlets. The repo file names carry an "8081" prefix for organisation,
# but a public Java class name cannot start with a digit, so they are staged to the
# class file names the sources actually declare (UploadServlet / InternalProjectServlet /
# PreviewServlet) before compiling.
cp -- "$root/was/8081UploadServlet.java"          "$src/UploadServlet.java"
cp -- "$root/was/8081InternalProjectServlet.java" "$src/InternalProjectServlet.java"
cp -- "$root/was/8081PreviewServlet.java"         "$src/PreviewServlet.java"

javac --release 17 -encoding UTF-8 -cp "$api" -d "$app/WEB-INF/classes" "$src"/*.java
cp -- "$driver" "$app/WEB-INF/lib/"
if [[ $# == 4 ]]; then cp -- "$4" "$app/upload.html"; fi
jar --create --file "$stage/a01-vuln.war" -C "$app" .
# Only publish a completed artifact; noclobber guards against an existing/concurrent file.
(set -o noclobber; cat "$stage/a01-vuln.war" > "$out")
echo "Built $out"
