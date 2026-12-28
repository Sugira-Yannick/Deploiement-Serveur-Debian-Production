![Serveur Debian de production](https://repository-images.githubusercontent.com/1142085389/40859bdd-4245-4fbf-874d-a74830f56583)

# Serveur Debian 13 de production

Installation minimale puis durcissement complet d'un serveur Debian 13 : SSH par clé, noyau, pare-feu nftables, Fail2ban, sudo par rôles, LVM chiffré LUKS2, GRUB protégé, audit Lynis.

**Dossier en ligne :** https://sugira-yannick.github.io/Deploiement-Serveur-Debian-Production/

**Anatomy interactive :** https://sugira-yannick.github.io/Deploiement-Serveur-Debian-Production/Serveur_Debian_Anatomy.html
30 briques en 8 zones, 8 trajets simulés et des captures reconstituées, de l'installation à l'audit.

| | |
|---|---|
| Système | Debian 13, sans interface graphique |
| Date | 22 janvier 2026 |
| Référentiels | ISO 27001/27002, ITIL, RGPD, NIST CSF |
| Audit | Lynis, hardening index 72 puis 80 après corrections |

## Démarche

Préparation, configuration, sécurisation, validation. Chaque réglage est justifié dans le dossier par la mesure ISO 27002 qu'il couvre.

| Couche | Mesures |
|---|---|
| Réseau | IP statique, `rp_filter`, redirections et source routing coupés, SYN cookies |
| SSH | port 2222, root interdit, connexion par clé ed25519, `AllowUsers`, 3 essais, forwarding désactivé |
| Pare-feu | nftables `policy drop`, SSH limité à 10 nouvelles connexions/min, journalisation des rejets |
| Force brute | Fail2ban sur SSH |
| Comptes | `pam_pwquality` (12 caractères), sudo par rôles dans `/etc/sudoers.d/roles`, commandes et arguments limités |
| Stockage | LVM sur LUKS2, montage via `crypttab` / `fstab` |
| Démarrage | GRUB protégé par mot de passe |
| Noyau | ASLR complet, `kptr_restrict`, `dmesg_restrict` |

Extrait de la politique nftables :

```nft
chain input {
  type filter hook input priority 0; policy drop;
  iif lo accept
  ct state established,related accept
  tcp dport 2222 ct state new limit rate 10/minute accept
  limit rate 5/minute log prefix "NFT DROP: "
}
```

## Validation

| | |
|---|---|
| ![Règles nftables](Images/3.2-nftables-Rules.png) | ![Fail2ban](Images/4.3-fail2ban-Status.png) |
| Règles actives | Fail2ban en service |
| ![LVM](Images/5.1-LVM-lsblk.png) | ![Lynis](Images/7.3-Lynis-Score.png) |
| Volume chiffré monté | Second audit Lynis : 80 |

Sortie brute du premier audit (72) : [`docs/audit-lynis.txt`](docs/audit-lynis.txt). Le second (80) figure dans les captures. Les points restants et leur traitement sont dans le plan d'amélioration en fin de dossier.

## Script

`scripts/setup-server.sh` pose la base : SSH, nftables, Fail2ban, mots de passe et noyau. La clé SSH du compte doit être déposée avant.

```bash
sudo ./scripts/setup-server.sh <compte_admin>
```

## Contenu du dépôt

```text
index.html                   dossier technique complet
Serveur_Debian_Anatomy.html  Anatomy interactive du serveur
scripts/setup-server.sh      script de déploiement
docs/audit-lynis.txt         sortie brute du premier audit Lynis
Images/                      captures de chaque étape
```

## Licence

Documentation sous licence [CC BY-NC-SA 4.0](LICENSE).
