#!/bin/bash
# setup-server.sh : pose la base sécurisée d'un serveur Debian 13.
#
# Usage   : sudo ./setup-server.sh <compte_admin>
# Prérequis : le compte existe et sa clé publique est déjà dans ~/.ssh/authorized_keys.
# Le script peut être relancé : il réécrit les mêmes fichiers.

set -euo pipefail

PORT_SSH=2222
ADMIN="${1:-}"

arret() { echo "ARRÊT : $*" >&2; exit 1; }

# --- Contrôles, avant toute modification ---
[ "$(id -u)" -eq 0 ] || arret "à lancer avec sudo."
[ -n "$ADMIN" ] || arret "usage : $0 <compte_admin>"
[ "$ADMIN" != root ] || arret "root ne pourra plus se connecter en SSH, choisir un autre compte."
id "$ADMIN" >/dev/null 2>&1 || arret "le compte $ADMIN n'existe pas."
CLES="$(getent passwd "$ADMIN" | cut -d: -f6)/.ssh/authorized_keys"
[ -s "$CLES" ] || arret "aucune clé dans $CLES : lancer d'abord ssh-copy-id depuis le client."

# --- Paquets ---
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get upgrade -y
apt-get install -y sudo openssh-server nftables fail2ban lynis rsyslog libpam-pwquality

# --- SSH : fichier séparé, lu avant le reste de sshd_config ---
cat > /etc/ssh/sshd_config.d/00-durcissement.conf <<CONF
Port $PORT_SSH
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
AllowUsers $ADMIN
MaxAuthTries 3
MaxSessions 2
LoginGraceTime 30
LogLevel VERBOSE
X11Forwarding no
AllowTcpForwarding no
AllowAgentForwarding no
PermitTunnel no
CONF
install -d -m 0755 -o root -g root /run/sshd
sshd -t || arret "configuration SSH invalide, service non relancé."

# --- Pare-feu ---
cat > /etc/nftables.conf <<CONF
#!/usr/sbin/nft -f
flush ruleset

table inet filter {
  chain input {
    type filter hook input priority 0; policy drop;
    iif lo accept
    ct state established,related accept
    ip protocol icmp accept
    ip6 nexthdr icmpv6 accept
    tcp dport $PORT_SSH ct state new limit rate 10/minute accept
    limit rate 5/minute log prefix "NFT DROP: "
    drop
  }
  chain forward {
    type filter hook forward priority 0; policy drop;
  }
  chain output {
    type filter hook output priority 0; policy accept;
  }
}
CONF
nft -c -f /etc/nftables.conf || arret "règles nftables invalides, non chargées."

# --- Fail2ban : lecture du journal systemd ---
cat > /etc/fail2ban/jail.local <<CONF
[sshd]
enabled = true
port = $PORT_SSH
backend = systemd
maxretry = 3
findtime = 600
bantime = 3600
CONF

# --- Mots de passe ---
mkdir -p /etc/security/pwquality.conf.d
cat > /etc/security/pwquality.conf.d/50-durcissement.conf <<CONF
minlen = 12
difok = 3
CONF

# --- Noyau ---
cat > /etc/sysctl.d/99-hardening.conf <<CONF
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1
net.ipv4.ip_forward = 0
net.ipv4.tcp_syncookies = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv6.conf.all.accept_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
kernel.randomize_va_space = 2
kernel.kptr_restrict = 2
kernel.dmesg_restrict = 1
CONF

# --- Application : SSH d'abord, pour que 2222 réponde quand le pare-feu se ferme ---
sysctl --system >/dev/null
systemctl enable ssh nftables fail2ban
systemctl restart ssh
systemctl restart nftables
systemctl restart fail2ban   # après nftables : « flush ruleset » efface aussi ses règles

echo "Terminé. Garder cette session ouverte et tester depuis le client :"
echo "  ssh -p $PORT_SSH $ADMIN@<adresse_du_serveur>"
