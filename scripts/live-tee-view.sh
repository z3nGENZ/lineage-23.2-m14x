#!/bin/bash
while true; do
  clear
  echo "=== LIVE TEE FIX WORK - UM-WHO ==="
  date
  echo
  echo "--- Chal raha kaam (build/process) ---"
  ps -eo pid,etime,cmd | grep -E "ninja|mka|run-build|soong|bacon" | grep -v grep | head -n 10
  echo "(upar khali hai matlab abhi TEE jaanch chal rahi hai, rebuild shuru nahi hua)"
  echo
  echo "--- Aakhri boot bug (keymint TEE) ---"
  grep -h -i -m 3 -E "Failed to encrypt blob|SECURE_HW_COMMUNICATION" ~/lineage-f14-work/logs/boot-fail-zygote64-20261222/dropbox/system_server_crash@*.txt 2>/dev/null | head -n 3 | cut -c1-160
  echo
  echo "--- Build log aakhri lines ---"
  tail -n 12 ~/lineage-f14-work/logs/build.log 2>/dev/null
  echo
  echo "--- Haal me badli files (TEE fix) ---"
  find ~/lineage-f14-work/source/device/samsung ~/lineage-f14-work/source/vendor/samsung -type f -mmin -60 2>/dev/null | head -n 15
  echo
  echo "Har 5 second me refresh hota hai. Band karne ke liye Ctrl+C"
  sleep 5
done
