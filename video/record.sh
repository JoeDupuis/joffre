game=$(cat game.txt)
adb logcat > logcat-all.log &
logs=$!
CHANNEL=chrome JOIN=after SHOT=friend.png node friend.cjs "$game" marc > friend.log 2>&1 &
friend=$!
node drive.mjs "$game" 2>&1 | tee drive.log
result=${PIPESTATUS[0]}
kill $friend
kill $logs
grep -i "joffre\|CallService\|AndroidRuntime\|chromium\|lowmemorykiller\|Fatal\|crash" logcat-all.log | tail -400 > logcat.log
rm logcat-all.log
exit $result
