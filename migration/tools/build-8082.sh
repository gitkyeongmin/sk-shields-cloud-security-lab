#!/usr/bin/env bash
# Build an offline reconstruction; this script never installs a WAR or restarts Tomcat.
set -euo pipefail
if [[ $# -lt 3 || $# -gt 4 ]]; then
  echo 'Usage: bash tools/build-8082.sh SERVLET_API_JAR MYSQL_CONNECTOR_JAR NEW_OUTPUT_WAR [ACTUAL_8082_DOCUMENTS_HTML]' >&2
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
app="$stage/webapp"
mkdir -p "$app/WEB-INF/classes" "$app/WEB-INF/lib"
javac --release 17 -encoding UTF-8 -cp "$api" -d "$app/WEB-INF/classes" \
  "$root"/was/shared/src/lab/*.java "$root"/was/a01-upload/src/lab/*.java
cp -- "$driver" "$app/WEB-INF/lib/"
cp -- "$root/web/responses/8082/upload.html" "$app/upload.html"
if [[ $# == 4 ]]; then cp -- "$4" "$app/documents.html"; fi
jar --create --file "$stage/a01-upload.war" -C "$app" .
# Only publish completed output; noclobber protects against concurrent creation.
(set -o noclobber; cat "$stage/a01-upload.war" > "$out")
echo "Built $out"

