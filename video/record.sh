game=$(cat game.txt)
CHANNEL=chrome JOIN=after SHOT=friend.png node friend.cjs "$game" marc > friend.log 2>&1 &
friend=$!
node drive.mjs "$game" 2>&1 | tee drive.log
result=${PIPESTATUS[0]}
kill $friend
adb logcat -d | grep -i "joffre\|CallService\|AndroidRuntime\|chromium" | tail -200 > logcat.log
exit $result
