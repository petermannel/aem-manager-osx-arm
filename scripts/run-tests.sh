#!/bin/bash
# Runs the command line test harness: compiles the app's model/action sources together with
# Tests/harness/*.swift (Swift 6 mode), starts a mock AEM on a free port and runs the tests.
# Exit code 0 only if every test passed.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/aem-manager-osx"
H="$ROOT/Tests/harness"

# App sources the harness compiles in addition to the core files.
HARNESS_APP_SOURCES=(InstanceDraft.swift InstanceStore.swift InstanceIcons.swift InstanceMenu.swift StatusBarItem.swift InstanceListView.swift VersionCheck.swift)

WORK="$(cd "$(mktemp -d -t aem-manager-tests)" && pwd -P)"
MOCK_PID=""
cleanup() {
    [ -n "$MOCK_PID" ] && kill "$MOCK_PID" 2>/dev/null || true
    # JVMs started by the tests run the test jar from $WORK
    pkill -f "$WORK/jar/aem-quickstart-test.jar" 2>/dev/null || true
    rm -rf "$WORK"
}
trap cleanup EXIT

mkdir -p "$WORK/jar" "$WORK/compat" "$WORK/bin"

# Test quickstart jar
( cd "$WORK/jar" && cp "$H/jar/Main.java" . && javac Main.java \
  && printf 'Main-Class: Main\n' > m.txt && jar cfm aem-quickstart-test.jar m.txt Main.class )

# Archive as written by v0.1.8 (legacy NSCoding API)
swiftc -module-name old "$H/legacy/old.swift" -o "$WORK/bin/old" 2>/dev/null
"$WORK/bin/old" "$WORK/compat/old.bin"

# Harness binary
SOURCES=("$APP/AEMInstance.swift" "$APP/AemActions.swift" "$APP/BundleStatus.swift" "$APP/RunMode.swift")
for f in "${HARNESS_APP_SOURCES[@]+"${HARNESS_APP_SOURCES[@]}"}"; do SOURCES+=("$APP/$f"); done
swiftc -swift-version 6 -module-name aem_manager_osx "${SOURCES[@]}" "$H"/*.swift -o "$WORK/bin/runtests"

# Mock AEM on a free port
PORT="$(python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')"
python3 -I "$H/mock_aem.py" "$PORT" "$WORK/requests.log" >/dev/null 2>&1 &
MOCK_PID=$!
disown "$MOCK_PID"
for _ in $(seq 50); do
    curl -s -o /dev/null "http://127.0.0.1:$PORT/__set?noop=1" && break
    sleep 0.1
done

"$WORK/bin/runtests" "$WORK" "$PORT" | tee "$WORK/result.txt"
grep -q 'RESULT: [0-9]* passed, 0 failed' "$WORK/result.txt"
