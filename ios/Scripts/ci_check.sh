#!/bin/bash
# ci_check.sh PART: runs one part of the simulator checks from the shared test products in /tmp/p.
#   unit    the app's tests
#   nav     the navigation regressions, on a small phone
#   light, dark   a picture of every screen
#   audit1..3     Apple's accessibility audits of every screen, a third each
# Pictures and audit tables go to the branch mihrab-look-PART.
set -uo pipefail
PART=$1; RUN=$(ls /tmp/p/*.xctestrun | head -1)
UDID=$(xcrun simctl list devices available --json | PART=$PART python3 -c "
import json, os, sys
d = json.load(sys.stdin)['devices']
c = [(k, x) for k, v in d.items() if 'iOS' in k for x in v if 'iPhone' in x['name']]
c.sort(key=lambda t: (t[0], (os.environ['PART'] not in ('unit', 'nav')) and 'Pro Max' in t[1]['name']))
print(c[-1][1]['udid'])")
boot() { xcrun simctl boot "$UDID" || true; xcrun simctl bootstatus "$UDID" -b > /dev/null 2>&1 || true; }
boot
# Permission dialogs would cover the screens, and endless motion keeps the test runner waiting.
xcrun simctl install "$UDID" "$(ls -d /tmp/p/*-iphonesimulator/Mihrab.app | head -1)"
for s in camera microphone location photos; do xcrun simctl privacy "$UDID" grant $s com.basir.mihrab || true; done
xcrun simctl spawn "$UDID" defaults write com.apple.Accessibility ReduceMotionEnabled -bool true || true

U=MihrabUITests/MihrabUITests
case $PART in
  unit) T=(-skip-testing:MihrabUITests);;
  nav) T=(-only-testing:$U/testChangingLocationKeepsNavigationWorking -only-testing:$U/testAssistantAnswersSeveralQuestionsInARow
          -only-testing:$U/testZakatFieldsTakeNumbers -test-timeouts-enabled YES -default-test-execution-time-allowance 420
          -retry-tests-on-failure -test-iterations 2);; # a slow runner now and then drops a tap
  light|dark) T=(-only-testing:MihrabUITests/MihrabScreenshotTests/test08_AllScreens); xcrun simctl ui "$UDID" appearance "$PART";;
  audit*) T=(-only-testing:MihrabUITests/MihrabScreenshotTests/test09_AuditAllScreens); export TEST_RUNNER_SHOT_SHARD="${PART#audit}/3";;
esac

rm -f /tmp/mihrab-tour*
ok=1
for try in 1 2 3; do
  rm -rf r.xcresult
  xcodebuild test-without-building -xctestrun "$RUN" -destination "id=$UDID" "${T[@]}" -resultBundlePath r.xcresult > "$PART.log" 2>&1; ok=$?
  grep -q "Executed [1-9]" "$PART.log" && break
  # The runner sometimes fails to start ("Timed out waiting for AX loaded notification").
  echo "try $try: $(grep -E 'error|Timed out' "$PART.log" | head -2)"; xcrun simctl shutdown "$UDID" || true; boot
done
grep -E "error:|Executed|Test Case.*failed" "$PART.log" | sort -u | head -80 | sed 's/^/QQ /'
grep -q "Executed [1-9]" "$PART.log" || { echo "QQ no test ran"; ok=1; }
if [ $ok -ne 0 ]; then
  python3 "$(dirname "$0")/print_crash_reports.py" || true
  xcrun simctl spawn "$UDID" log show --last 15m --style compact --predicate 'process == "Mihrab" AND eventMessage CONTAINS "MIHRAB-HANG"' 2>/dev/null | tail -150 || true
fi
[ "$PART" = unit ] && exit $ok
# What the main thread was doing whenever it was held for seconds: any frame of the app's own code is a defect to fix.
xcrun simctl spawn "$UDID" log show --last 60m --style compact --predicate 'process == "Mihrab" AND eventMessage CONTAINS "MIHRAB-HANG"' 2>/dev/null | python3 -c "
import re, sys
for part in re.split(r'MIHRAB-HANG ', sys.stdin.read())[1:]:
    lines = [l.strip() for l in part.splitlines() if l.strip()]
    own = [l[:150] for l in lines[1:] if l.startswith('Mihrab')]
    print('QQ held', lines[0].split(' stack')[0], '| top:', ' / '.join(l[:70] for l in lines[1:3]), '| own:', ' / '.join(own[:4]) or 'none')" || true
echo "QQ load: $(uptime | sed 's/.*load/load/')"
[ -f /tmp/mihrab-tour-times ] && echo "QQ main thread held (ms): $(cat /tmp/mihrab-tour-times)"

mkdir -p shots && xcrun xcresulttool export attachments --path r.xcresult --output-path shots > /dev/null || true
cd shots && for f in *.png; do [ -f "$f" ] && sips -Z 1100 "$f" > /dev/null; done
git init -q -b "mihrab-look-$PART"; git config user.name github-actions; git config user.email github-actions@users.noreply.github.com
echo "$GITHUB_SHA" > sha.txt; git add -A; git commit -qm "Screens of $GITHUB_SHA"
for t in 1 2 3 4 5; do git push -q -f "https://x-access-token:${GITHUB_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" "mihrab-look-$PART" && break; sleep 15; done
exit $ok
