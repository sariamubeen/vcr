#!/usr/bin/env bash
set -euo pipefail

# VRQ Threat Hunting Evidence Script
# Runs three lab-safe hunts and stores output in ~/vrq_threat_hunt_evidence.txt

OUT="$HOME/vrq_threat_hunt_evidence.txt"

{
echo "VRQ Threat Hunting Evidence"
echo "Generated: $(date)"
echo "User: $(whoami)"
echo "Host: $(hostname)"
echo "IP Addresses:"
ip -br a || true
echo ""

echo "================ HUNT 1: FAILED LOGIN / BRUTE FORCE ================"
echo "Objective: Search Linux authentication logs for failed login activity."
echo ""
echo "[auth.log failed password events]"
sudo grep -i "failed password" /var/log/auth.log 2>/dev/null | tail -30 || echo "No /var/log/auth.log failed password entries found."
echo ""
echo "[journalctl failed password events]"
sudo journalctl 2>/dev/null | grep -i "failed password" | tail -30 || echo "No journalctl failed password entries found."
echo ""

echo "================ HUNT 2: INTERNAL PORT SCAN / RECON ================"
echo "Objective: Identify exposed services and validate internal recon visibility."
echo ""
echo "[Listening services]"
sudo ss -tulpn || true
echo ""
echo "[Optional nmap result against local Git-Repo host]"
if command -v nmap >/dev/null 2>&1; then
  HOST_IP="$(hostname -I | awk '{print $1}')"
  echo "Running: nmap -p 22,80,443,8080,9094 ${HOST_IP}"
  nmap -p 22,80,443,8080,9094 "${HOST_IP}" || true
else
  echo "nmap not installed. Install with: sudo apt install -y nmap"
fi
echo ""

echo "================ HUNT 3: SUSPICIOUS COMMAND EXECUTION ================"
echo "Objective: Review commands related to admin activity, downloads, discovery, containers, and Kubernetes."
echo ""
echo "[Recent shell history]"
history | tail -40 || true
echo ""
echo "[Filtered shell history]"
history | egrep "sudo|curl|wget|ssh|nmap|docker|kubectl|k3s|whoami|ip a|ss -tulpn" | tail -40 || true
echo ""
echo "[sudo/auth events]"
sudo grep -i "sudo" /var/log/auth.log 2>/dev/null | tail -40 || echo "No sudo entries found in /var/log/auth.log."
echo ""

echo "================ OPTIONAL GITLAB LOG REVIEW ================"
if [ -d /var/log/gitlab ]; then
  echo "[GitLab log directories]"
  sudo ls /var/log/gitlab || true
  echo ""
  echo "[GitLab errors/auth-related strings]"
  sudo grep -Ri "failed\|invalid\|denied\|error" /var/log/gitlab/gitlab-rails/production.log 2>/dev/null | tail -30 || echo "No matching GitLab production.log entries found."
else
  echo "/var/log/gitlab not found."
fi

} | tee "$OUT"

echo ""
echo "[+] Evidence saved to: $OUT"
echo "[+] TAKE SCREENSHOTS of the output and/or use the text file in your report."
