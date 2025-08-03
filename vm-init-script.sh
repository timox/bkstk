#!/bin/bash

# =====================================================
# SCRIPT D'INITIALISATION VM DEBIAN POUR DOCKER
# =====================================================
# Ce script configure une VM Debian fraîche pour Docker
# - Déplace Docker vers /data/docker
# - Configure l'IP statique
# - Configure les sauvegardes
# - Ne peut être exécuté qu'une seule fois
# =====================================================

set -e

# =====================================
# CONFIGURATION - À MODIFIER
# =====================================

# Configuration réseau
NETWORK_INTERFACE="ens192"          # Interface réseau VMware (peut être ens33, ens160, etc.)
STATIC_IP="192.168.1.100"          # IP statique souhaitée
NETMASK="255.255.255.0"            # Masque de sous-réseau
GATEWAY="192.168.1.1"              # Passerelle
DNS1="8.8.8.8"                      # DNS primaire
DNS2="8.8.4.4"                      # DNS secondaire
HOSTNAME="docker-vm"                # Nom de la machine

# Configuration Docker
DOCKER_DATA_PATH="/data/docker"     # Nouveau chemin pour Docker
DOCKER_COMPOSE_VERSION="2.24.1"     # Version docker-compose

# Configuration disque
DATA_DISK="/dev/sdb"                # Disque additionnel pour /data (optionnel)
DATA_PARTITION="${DATA_DISK}1"      # Partition à créer
DATA_MOUNT="/data"                  # Point de montage

# Configuration backup
BACKUP_PATH="/data/backups"         # Chemin des sauvegardes
BACKUP_SCHEDULE="0 2 * * *"         # Cron pour backup quotidien

# Configuration système
TIMEZONE="Europe/Paris"             # Timezone
LOCALE="fr_FR.UTF-8"                # Locale

# =====================================
# COULEURS ET LOGGING
# =====================================

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m'

LOGFILE="/var/log/vm-init.log"
LOCKFILE="/var/run/vm-init.lock"
COMPLETED_FLAG="/etc/vm-init.completed"

# Fonction de logging
log() {
    echo -e "${BLUE}[$(date '+%Y-%m-%d %H:%M:%S')]${NC} $1" | tee -a "$LOGFILE"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1" | tee -a "$LOGFILE"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1" | tee -a "$LOGFILE"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1" | tee -a "$LOGFILE"
}

log_section() {
    echo -e "\n${MAGENTA}========================================${NC}" | tee -a "$LOGFILE"
    echo -e "${MAGENTA}$1${NC}" | tee -a "$LOGFILE"
    echo -e "${MAGENTA}========================================${NC}" | tee -a "$LOGFILE"
}

# =====================================
# VÉRIFICATIONS PRÉLIMINAIRES
# =====================================

check_prerequisites() {
    log_section "VÉRIFICATIONS PRÉLIMINAIRES"
    
    # Vérifier si déjà exécuté
    if [ -f "$COMPLETED_FLAG" ]; then
        log_error "Ce script a déjà été exécuté!"
        log_warning "Pour réexécuter, supprimez: $COMPLETED_FLAG"
        exit 1
    fi
    
    # Vérifier le lock
    if [ -f "$LOCKFILE" ]; then
        log_error "Une autre instance est en cours d'exécution!"
        exit 1
    fi
    
    # Créer le lock
    touch "$LOCKFILE"
    trap "rm -f $LOCKFILE" EXIT
    
    # Vérifier root
    if [ "$EUID" -ne 0 ]; then
        log_error "Ce script doit être exécuté en root!"
        exit 1
    fi
    
    # Vérifier l'OS
    if [ ! -f /etc/debian_version ]; then
        log_error "Ce script est uniquement pour Debian!"
        exit 1
    fi
    
    DEBIAN_VERSION=$(cat /etc/debian_version)
    log "Debian version: $DEBIAN_VERSION"
    
    # Vérifier VMware Tools
    if systemctl is-active --quiet open-vm-tools; then
        log_success "VMware Tools détecté"
    else
        log_warning "VMware Tools non détecté - Installation recommandée"
    fi
    
    log_success "Vérifications préliminaires OK"
}

# =====================================
# CONFIGURATION SYSTÈME DE BASE
# =====================================

configure_system() {
    log_section "CONFIGURATION SYSTÈME"
    
    # Mise à jour du système
    log "Mise à jour des paquets..."
    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get upgrade -y
    
    # Installation des paquets essentiels
    log "Installation des paquets essentiels..."
    DEBIAN_FRONTEND=noninteractive apt-get install -y \
        curl \
        wget \
        gnupg \
        lsb-release \
        ca-certificates \
        apt-transport-https \
        software-properties-common \
        net-tools \
        htop \
        iotop \
        iftop \
        vim \
        nano \
        git \
        sudo \
        ufw \
        fail2ban \
        unattended-upgrades \
        ntp \
        ntpdate \
        rsync \
        zip \
        unzip \
        jq \
        parted \
        open-vm-tools \
        bash-completion \
        screen \
        tmux
    
    # Configuration timezone
    log "Configuration timezone: $TIMEZONE"
    timedatectl set-timezone "$TIMEZONE"
    
    # Configuration locale
    log "Configuration locale: $LOCALE"
    locale-gen "$LOCALE"
    update-locale LANG="$LOCALE"
    
    # Configuration hostname
    log "Configuration hostname: $HOSTNAME"
    hostnamectl set-hostname "$HOSTNAME"
    echo "127.0.1.1 $HOSTNAME" >> /etc/hosts
    
    log_success "Configuration système terminée"
}

# =====================================
# CONFIGURATION RÉSEAU
# =====================================

configure_network() {
    log_section "CONFIGURATION RÉSEAU"
    
    # Détection de l'interface si non spécifiée
    if [ -z "$NETWORK_INTERFACE" ] || [ ! -e "/sys/class/net/$NETWORK_INTERFACE" ]; then
        NETWORK_INTERFACE=$(ip -o link show | awk -F': ' '{print $2}' | grep -E '^(ens|eth)' | head -1)
        log_warning "Interface auto-détectée: $NETWORK_INTERFACE"
    fi
    
    # Backup de la configuration actuelle
    if [ -f /etc/network/interfaces ]; then
        cp /etc/network/interfaces /etc/network/interfaces.backup
        log "Sauvegarde de la configuration réseau existante"
    fi
    
    # Configuration IP statique avec Netplan (Debian 12+) ou interfaces
    if [ -d /etc/netplan ]; then
        log "Configuration avec Netplan..."
        cat > /etc/netplan/01-netcfg.yaml << EOF
network:
  version: 2
  renderer: networkd
  ethernets:
    $NETWORK_INTERFACE:
      dhcp4: no
      dhcp6: no
      addresses:
        - $STATIC_IP/${NETMASK##*.}
      gateway4: $GATEWAY
      nameservers:
        addresses:
          - $DNS1
          - $DNS2
EOF
        netplan apply
    else
        log "Configuration avec /etc/network/interfaces..."
        cat > /etc/network/interfaces << EOF
# This file describes the network interfaces available on your system
# and how to activate them. For more information, see interfaces(5).

source /etc/network/interfaces.d/*

# The loopback network interface
auto lo
iface lo inet loopback

# The primary network interface
auto $NETWORK_INTERFACE
iface $NETWORK_INTERFACE inet static
    address $STATIC_IP
    netmask $NETMASK
    gateway $GATEWAY
    dns-nameservers $DNS1 $DNS2
EOF
        
        # Redémarrer le réseau
        systemctl restart networking
    fi
    
    # Vérification
    sleep 5
    if ip addr show $NETWORK_INTERFACE | grep -q "$STATIC_IP"; then
        log_success "IP statique configurée: $STATIC_IP"
    else
        log_error "Échec de la configuration IP!"
        exit 1
    fi
    
    # Test de connectivité
    if ping -c 1 8.8.8.8 &> /dev/null; then
        log_success "Connectivité Internet OK"
    else
        log_warning "Pas de connectivité Internet"
    fi
}

# =====================================
# CONFIGURATION DISQUE DATA
# =====================================

configure_data_disk() {
    log_section "CONFIGURATION DISQUE DATA"
    
    # Vérifier si un disque additionnel existe
    if [ -b "$DATA_DISK" ]; then
        log "Disque additionnel détecté: $DATA_DISK"
        
        # Vérifier si déjà partitionné
        if [ ! -b "$DATA_PARTITION" ]; then
            log "Création de la partition..."
            
            # Créer une partition GPT
            parted -s "$DATA_DISK" mklabel gpt
            parted -s "$DATA_DISK" mkpart primary ext4 0% 100%
            
            # Attendre que la partition soit créée
            sleep 2
            
            # Formater en ext4
            log "Formatage de la partition..."
            mkfs.ext4 -F "$DATA_PARTITION"
            
            # Optimisations ext4
            tune2fs -m 1 "$DATA_PARTITION"  # Réserver seulement 1% pour root
            tune2fs -O ^has_journal "$DATA_PARTITION"  # Désactiver le journal pour SSD (optionnel)
        else
            log "Partition existante détectée"
        fi
        
        # Créer le point de montage
        mkdir -p "$DATA_MOUNT"
        
        # Obtenir l'UUID
        UUID=$(blkid -s UUID -o value "$DATA_PARTITION")
        
        # Ajouter à fstab si pas déjà présent
        if ! grep -q "$UUID" /etc/fstab; then
            echo "UUID=$UUID $DATA_MOUNT ext4 defaults,noatime,nodiratime 0 2" >> /etc/fstab
            log "Ajout à /etc/fstab"
        fi
        
        # Monter
        mount -a
        
        # Vérification
        if mountpoint -q "$DATA_MOUNT"; then
            log_success "Disque data monté sur $DATA_MOUNT"
            df -h "$DATA_MOUNT"
        else
            log_error "Échec du montage du disque data"
            exit 1
        fi
    else
        log_warning "Pas de disque additionnel - Création de $DATA_MOUNT sur le disque système"
        mkdir -p "$DATA_MOUNT"
    fi
    
    # Créer les sous-répertoires
    mkdir -p "$DOCKER_DATA_PATH"
    mkdir -p "$BACKUP_PATH"
    mkdir -p "$DATA_MOUNT/applications"
    mkdir -p "$DATA_MOUNT/logs"
    
    # Permissions
    chmod 755 "$DATA_MOUNT"
    
    log_success "Configuration disque data terminée"
}

# =====================================
# INSTALLATION DOCKER
# =====================================

install_docker() {
    log_section "INSTALLATION DOCKER"
    
    # Vérifier si Docker est déjà installé
    if command -v docker &> /dev/null; then
        log_warning "Docker déjà installé"
        docker --version
    else
        log "Installation de Docker..."
        
        # Ajout du repository Docker
        curl -fsSL https://download.docker.com/linux/debian/gpg | gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg
        
        echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/debian $(lsb_release -cs) stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null
        
        # Installation
        apt-get update
        DEBIAN_FRONTEND=noninteractive apt-get install -y \
            docker-ce \
            docker-ce-cli \
            containerd.io \
            docker-compose-plugin
        
        log_success "Docker installé"
    fi
    
    # Installation docker-compose standalone
    if [ ! -f /usr/local/bin/docker-compose ]; then
        log "Installation de docker-compose standalone..."
        curl -L "https://github.com/docker/compose/releases/download/v${DOCKER_COMPOSE_VERSION}/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
        chmod +x /usr/local/bin/docker-compose
        log_success "docker-compose installé"
    fi
}

# =====================================
# CONFIGURATION DOCKER
# =====================================

configure_docker() {
    log_section "CONFIGURATION DOCKER"
    
    # Arrêter Docker
    log "Arrêt de Docker..."
    systemctl stop docker
    systemctl stop containerd
    
    # Déplacer les données Docker existantes si nécessaire
    if [ -d /var/lib/docker ] && [ ! -L /var/lib/docker ]; then
        log "Déplacement des données Docker vers $DOCKER_DATA_PATH..."
        
        # S'assurer que le répertoire cible existe
        mkdir -p "$DOCKER_DATA_PATH"
        
        # Copier les données existantes
        if [ "$(ls -A /var/lib/docker)" ]; then
            rsync -avx /var/lib/docker/ "$DOCKER_DATA_PATH/"
        fi
        
        # Sauvegarder l'ancien répertoire
        mv /var/lib/docker /var/lib/docker.old
        
        # Créer le lien symbolique
        ln -s "$DOCKER_DATA_PATH" /var/lib/docker
        
        log_success "Données Docker déplacées"
    elif [ ! -d /var/lib/docker ]; then
        # Si Docker n'a jamais été lancé
        mkdir -p "$DOCKER_DATA_PATH"
        ln -s "$DOCKER_DATA_PATH" /var/lib/docker
    fi
    
    # Configuration daemon.json
    log "Configuration du daemon Docker..."
    cat > /etc/docker/daemon.json << EOF
{
    "data-root": "$DOCKER_DATA_PATH",
    "storage-driver": "overlay2",
    "storage-opts": [
        "overlay2.override_kernel_check=true"
    ],
    "log-driver": "json-file",
    "log-opts": {
        "max-size": "100m",
        "max-file": "10"
    },
    "live-restore": true,
    "userland-proxy": false,
    "ip-forward": true,
    "iptables": true,
    "ipv6": false,
    "fixed-cidr-v6": "",
    "default-address-pools": [
        {
            "base": "172.17.0.0/12",
            "size": 24
        }
    ],
    "dns": ["$DNS1", "$DNS2"],
    "dns-search": [],
    "insecure-registries": [],
    "registry-mirrors": [],
    "metrics-addr": "127.0.0.1:9323",
    "experimental": false,
    "features": {
        "buildkit": true
    },
    "builder": {
        "gc": {
            "enabled": true,
            "defaultKeepStorage": "20GB"
        }
    }
}
EOF
    
    # Configuration des limites système pour Docker
    log "Configuration des limites système..."
    cat > /etc/security/limits.d/docker.conf << EOF
* soft nofile 65536
* hard nofile 65536
* soft nproc 32768
* hard nproc 32768
root soft nofile 65536
root hard nofile 65536
root soft nproc 32768
root hard nproc 32768
EOF
    
    # Configuration sysctl pour Docker
    cat > /etc/sysctl.d/99-docker.conf << EOF
# Performance réseau
net.core.somaxconn = 1024
net.core.netdev_max_backlog = 5000
net.ipv4.tcp_max_syn_backlog = 8192
net.ipv4.ip_forward = 1
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1

# Limites fichiers
fs.file-max = 2097152
fs.inotify.max_user_watches = 524288
fs.inotify.max_user_instances = 8192

# Mémoire
vm.max_map_count = 262144
vm.swappiness = 10
vm.overcommit_memory = 1

# Sécurité
kernel.unprivileged_userns_clone = 1
kernel.unprivileged_bpf_disabled = 1
EOF
    
    sysctl -p /etc/sysctl.d/99-docker.conf
    
    # Démarrer Docker
    log "Démarrage de Docker..."
    systemctl daemon-reload
    systemctl start docker
    systemctl enable docker
    
    # Vérification
    if docker info | grep -q "Docker Root Dir: $DOCKER_DATA_PATH"; then
        log_success "Docker configuré avec succès sur $DOCKER_DATA_PATH"
    else
        log_warning "Configuration Docker appliquée mais vérifiez le chemin"
    fi
    
    # Test Docker
    if docker run --rm hello-world &> /dev/null; then
        log_success "Docker fonctionne correctement"
    else
        log_error "Docker ne fonctionne pas correctement"
    fi
}

# =====================================
# CONFIGURATION PARE-FEU
# =====================================

configure_firewall() {
    log_section "CONFIGURATION PARE-FEU"
    
    # Configuration UFW
    log "Configuration UFW..."
    
    # Règles par défaut
    ufw --force disable
    ufw --force reset
    ufw default deny incoming
    ufw default allow outgoing
    
    # Autoriser SSH
    ufw allow 22/tcp comment 'SSH'
    
    # Autoriser Docker (ports standards)
    ufw allow 2376/tcp comment 'Docker TLS'
    ufw allow 2377/tcp comment 'Docker Swarm'
    ufw allow 7946/tcp comment 'Docker Swarm discovery'
    ufw allow 7946/udp comment 'Docker Swarm discovery'
    ufw allow 4789/udp comment 'Docker overlay network'
    
    # Autoriser les applications (à personnaliser)
    ufw allow 80/tcp comment 'HTTP'
    ufw allow 443/tcp comment 'HTTPS'
    ufw allow 8080/tcp comment 'Application Web'
    
    # Docker et UFW
    # Ajouter les règles pour que Docker fonctionne avec UFW
    sed -i 's/DEFAULT_FORWARD_POLICY="DROP"/DEFAULT_FORWARD_POLICY="ACCEPT"/' /etc/default/ufw
    
    # Ajouter les règles Docker à UFW
    cat >> /etc/ufw/after.rules << 'EOF'

# BEGIN DOCKER RULES
*filter
:DOCKER-USER - [0:0]
:DOCKER-USER-ALLOW - [0:0]

-A DOCKER-USER -j DOCKER-USER-ALLOW
-A DOCKER-USER-ALLOW -j RETURN
-A DOCKER-USER -j DROP
COMMIT
# END DOCKER RULES
EOF
    
    # Activer UFW
    ufw --force enable
    ufw status verbose
    
    log_success "Pare-feu configuré"
}

# =====================================
# CONFIGURATION FAIL2BAN
# =====================================

configure_fail2ban() {
    log_section "CONFIGURATION FAIL2BAN"
    
    # Configuration SSH
    cat > /etc/fail2ban/jail.d/sshd.conf << EOF
[sshd]
enabled = true
port = ssh
filter = sshd
logpath = /var/log/auth.log
maxretry = 3
findtime = 300
bantime = 3600
ignoreip = 127.0.0.1/8 ::1 $STATIC_IP
EOF
    
    # Configuration Docker
    cat > /etc/fail2ban/jail.d/docker.conf << EOF
[docker-auth]
enabled = true
filter = docker-auth
port = 2376
logpath = /var/log/docker.log
maxretry = 5
findtime = 300
bantime = 3600
EOF
    
    # Filtre Docker
    cat > /etc/fail2ban/filter.d/docker-auth.conf << EOF
[Definition]
failregex = ^.*authentication failure.*\$
ignoreregex =
EOF
    
    # Redémarrer fail2ban
    systemctl restart fail2ban
    systemctl enable fail2ban
    
    log_success "Fail2ban configuré"
}

# =====================================
# CONFIGURATION SAUVEGARDES
# =====================================

configure_backups() {
    log_section "CONFIGURATION SAUVEGARDES"
    
    # Créer les répertoires
    mkdir -p "$BACKUP_PATH"/{docker,system,databases,applications}
    
    # Script de sauvegarde Docker
    cat > /usr/local/bin/backup-docker.sh << 'EOF'
#!/bin/bash

# Configuration
BACKUP_DIR="/data/backups/docker"
DATE=$(date +%Y%m%d_%H%M%S)
RETENTION_DAYS=30

# Couleurs
GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${GREEN}[BACKUP] Démarrage sauvegarde Docker - $(date)${NC}"

# Créer le répertoire de backup
mkdir -p "$BACKUP_DIR"

# Sauvegarde des volumes Docker
echo "Sauvegarde des volumes Docker..."
for volume in $(docker volume ls -q); do
    echo "  - Volume: $volume"
    docker run --rm \
        -v "$volume":/data \
        -v "$BACKUP_DIR":/backup \
        alpine tar czf "/backup/volume_${volume}_${DATE}.tar.gz" -C /data .
done

# Sauvegarde des conteneurs (export)
echo "Export des conteneurs..."
for container in $(docker ps -q); do
    name=$(docker inspect -f '{{.Name}}' $container | sed 's/^\///')
    echo "  - Container: $name"
    docker export $container | gzip > "$BACKUP_DIR/container_${name}_${DATE}.tar.gz"
done

# Sauvegarde de la configuration Docker
echo "Sauvegarde configuration Docker..."
tar czf "$BACKUP_DIR/docker_config_${DATE}.tar.gz" \
    /etc/docker \
    /usr/local/bin/docker-compose \
    2>/dev/null || true

# Sauvegarde des docker-compose.yml
echo "Sauvegarde des docker-compose.yml..."
find /data/applications -name "docker-compose.yml" -o -name "docker-compose.yaml" | \
    tar czf "$BACKUP_DIR/compose_files_${DATE}.tar.gz" -T - 2>/dev/null || true

# Nettoyage des anciens backups
echo "Nettoyage des backups > $RETENTION_DAYS jours..."
find "$BACKUP_DIR" -type f -name "*.tar.gz" -mtime +$RETENTION_DAYS -delete

# Statistiques
BACKUP_SIZE=$(du -sh "$BACKUP_DIR" | cut -f1)
BACKUP_COUNT=$(find "$BACKUP_DIR" -type f -name "*.tar.gz" | wc -l)

echo -e "${GREEN}[BACKUP] Terminé - Taille: $BACKUP_SIZE, Fichiers: $BACKUP_COUNT${NC}"
EOF
    
    chmod +x /usr/local/bin/backup-docker.sh
    
    # Script de sauvegarde système
    cat > /usr/local/bin/backup-system.sh << 'EOF'
#!/bin/bash

# Configuration
BACKUP_DIR="/data/backups/system"
DATE=$(date +%Y%m%d_%H%M%S)
RETENTION_DAYS=30

echo "[BACKUP] Sauvegarde système - $(date)"

# Créer le répertoire
mkdir -p "$BACKUP_DIR"

# Sauvegarde des configurations système
tar czf "$BACKUP_DIR/etc_${DATE}.tar.gz" \
    /etc \
    --exclude=/etc/docker/key.json \
    2>/dev/null || true

# Sauvegarde de la liste des paquets
dpkg --get-selections > "$BACKUP_DIR/packages_${DATE}.txt"
apt-mark showauto > "$BACKUP_DIR/packages_auto_${DATE}.txt"

# Sauvegarde des crontabs
crontab -l > "$BACKUP_DIR/crontab_root_${DATE}.txt" 2>/dev/null || true

# Sauvegarde des utilisateurs et groupes
cp /etc/passwd "$BACKUP_DIR/passwd_${DATE}.txt"
cp /etc/group "$BACKUP_DIR/group_${DATE}.txt"
cp /etc/shadow "$BACKUP_DIR/shadow_${DATE}.txt"
chmod 600 "$BACKUP_DIR/shadow_${DATE}.txt"

# Informations système
{
    echo "=== Informations Système ==="
    echo "Date: $(date)"
    echo "Hostname: $(hostname -f)"
    echo "IP: $(ip -4 addr show | grep inet | grep -v 127.0.0.1 | awk '{print $2}')"
    echo "Kernel: $(uname -r)"
    echo "Debian: $(cat /etc/debian_version)"
    echo "Docker: $(docker --version)"
    echo "=== Disques ==="
    df -h
    echo "=== Mémoire ==="
    free -h
} > "$BACKUP_DIR/sysinfo_${DATE}.txt"

# Nettoyage
find "$BACKUP_DIR" -type f -mtime +$RETENTION_DAYS -delete

echo "[BACKUP] Sauvegarde système terminée"
EOF
    
    chmod +x /usr/local/bin/backup-system.sh
    
    # Script de restauration
    cat > /usr/local/bin/restore-docker.sh << 'EOF'
#!/bin/bash

# Script de restauration Docker

BACKUP_DIR="/data/backups/docker"

echo "=== Restauration Docker ==="
echo "Backups disponibles:"
ls -lah "$BACKUP_DIR"/*.tar.gz | tail -10

echo ""
echo "Pour restaurer un volume:"
echo "docker run --rm -v VOLUME_NAME:/data -v $BACKUP_DIR:/backup alpine tar xzf /backup/BACKUP_FILE.tar.gz -C /data"

echo ""
echo "Pour restaurer un conteneur:"
echo "docker import $BACKUP_DIR/container_NAME_DATE.tar.gz IMAGE_NAME:restored"
EOF
    
    chmod +x /usr/local/bin/restore-docker.sh
    
    # Crontab pour les sauvegardes
    log "Configuration des sauvegardes automatiques..."
    (crontab -l 2>/dev/null; echo "# Sauvegardes automatiques") | crontab -
    (crontab -l 2>/dev/null; echo "$BACKUP_SCHEDULE /usr/local/bin/backup-docker.sh >> /var/log/backup-docker.log 2>&1") | crontab -
    (crontab -l 2>/dev/null; echo "0 3 * * 0 /usr/local/bin/backup-system.sh >> /var/log/backup-system.log 2>&1") | crontab -
    
    log_success "Sauvegardes configurées"
}

# =====================================
# MONITORING ET OUTILS
# =====================================

configure_monitoring() {
    log_section "CONFIGURATION MONITORING"
    
    # Installation de ctop (monitoring Docker)
    if [ ! -f /usr/local/bin/ctop ]; then
        log "Installation de ctop..."
        wget -q https://github.com/bcicen/ctop/releases/latest/download/ctop-linux-amd64 -O /usr/local/bin/ctop
        chmod +x /usr/local/bin/ctop
    fi
    
    # Installation de lazydocker
    if [ ! -f /usr/local/bin/lazydocker ]; then
        log "Installation de lazydocker..."
        curl -s https://raw.githubusercontent.com/jesseduffield/lazydocker/master/scripts/install_update_linux.sh | bash
        mv ~/.local/bin/lazydocker /usr/local/bin/ 2>/dev/null || true
    fi
    
    # Installation de dive (analyse images Docker)
    if [ ! -f /usr/local/bin/dive ]; then
        log "Installation de dive..."
        wget -q https://github.com/wagoodman/dive/releases/latest/download/dive_0.11.0_linux_amd64.deb
        dpkg -i dive_0.11.0_linux_amd64.deb
        rm dive_0.11.0_linux_amd64.deb
    fi
    
    # Script de monitoring système
    cat > /usr/local/bin/docker-health.sh << 'EOF'
#!/bin/bash

echo "=== État Docker ==="
docker system df
echo ""
echo "=== Conteneurs ==="
docker ps -a --format "table {{.Names}}\t{{.Status}}\t{{.Size}}"
echo ""
echo "=== Utilisation CPU/RAM ==="
docker stats --no-stream
echo ""
echo "=== Espace disque ==="
df -h | grep -E "^/|data"
echo ""
echo "=== Top processus ==="
ps aux | head -10
EOF
    
    chmod +x /usr/local/bin/docker-health.sh
    
    # Alias utiles
    cat >> /root/.bashrc << 'EOF'

# Alias Docker
alias d='docker'
alias dc='docker-compose'
alias dps='docker ps'
alias dpsa='docker ps -a'
alias dimg='docker images'
alias dlog='docker logs -f'
alias dexec='docker exec -it'
alias dprune='docker system prune -af'
alias dstats='docker stats'

# Alias système
alias ll='ls -lah'
alias backup-now='/usr/local/bin/backup-docker.sh'
alias docker-health='/usr/local/bin/docker-health.sh'

# Fonctions utiles
dsh() { docker exec -it "$1" /bin/bash || docker exec -it "$1" /bin/sh; }
dclean() { docker system prune -af --volumes; }
EOF
    
    log_success "Monitoring configuré"
}

# =====================================
# OPTIMISATIONS VMWARE
# =====================================

optimize_vmware() {
    log_section "OPTIMISATIONS VMWARE"
    
    # Installation VMware Tools si pas présent
    if ! systemctl is-active --quiet open-vm-tools; then
        log "Installation VMware Tools..."
        apt-get install -y open-vm-tools
        systemctl enable open-vm-tools
        systemctl start open-vm-tools
    fi
    
    # Optimisations kernel pour VMware
    cat >> /etc/sysctl.d/99-vmware.conf << EOF
# Optimisations VMware
vm.swappiness = 10
vm.dirty_ratio = 15
vm.dirty_background_ratio = 5
net.ipv4.tcp_timestamps = 0
net.ipv4.tcp_sack = 1
net.ipv4.tcp_window_scaling = 1
EOF
    
    sysctl -p /etc/sysctl.d/99-vmware.conf
    
    # Désactiver les services inutiles
    log "Désactivation des services inutiles..."
    systemctl disable bluetooth 2>/dev/null || true
    systemctl disable cups 2>/dev/null || true
    systemctl disable avahi-daemon 2>/dev/null || true
    
    # Configuration GRUB pour VMware
    if grep -q "quiet" /etc/default/grub; then
        sed -i 's/GRUB_CMDLINE_LINUX_DEFAULT="quiet"/GRUB_CMDLINE_LINUX_DEFAULT="quiet transparent_hugepage=never"/' /etc/default/grub
        update-grub
    fi
    
    log_success "Optimisations VMware appliquées"
}

# =====================================
# CONFIGURATION SÉCURITÉ
# =====================================

configure_security() {
    log_section "CONFIGURATION SÉCURITÉ"
    
    # SSH Hardening
    log "Durcissement SSH..."
    cp /etc/ssh/sshd_config /etc/ssh/sshd_config.backup
    
    cat >> /etc/ssh/sshd_config.d/99-hardening.conf << EOF
# SSH Hardening
PermitRootLogin prohibit-password
PasswordAuthentication yes
PubkeyAuthentication yes
PermitEmptyPasswords no
MaxAuthTries 3
MaxSessions 10
ClientAliveInterval 300
ClientAliveCountMax 2
LoginGraceTime 60
X11Forwarding no
AllowUsers root
Protocol 2
EOF
    
    systemctl restart sshd
    
    # Sécurité kernel
    cat > /etc/sysctl.d/99-security.conf << EOF
# Sécurité réseau
net.ipv4.conf.default.rp_filter = 1
net.ipv4.conf.all.rp_filter = 1
net.ipv4.tcp_syncookies = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv6.conf.all.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv6.conf.all.accept_source_route = 0
net.ipv4.conf.all.log_martians = 1
kernel.randomize_va_space = 2
fs.protected_hardlinks = 1
fs.protected_symlinks = 1
kernel.panic = 10
kernel.panic_on_oops = 1
EOF
    
    sysctl -p /etc/sysctl.d/99-security.conf
    
    # Configuration des mises à jour automatiques
    log "Configuration des mises à jour automatiques..."
    cat > /etc/apt/apt.conf.d/50unattended-upgrades << EOF
Unattended-Upgrade::Allowed-Origins {
    "\${distro_id}:\${distro_codename}";
    "\${distro_id}:\${distro_codename}-security";
    "\${distro_id}ESMApps:\${distro_codename}-apps-security";
    "\${distro_id}ESM:\${distro_codename}-infra-security";
};
Unattended-Upgrade::DevRelease "false";
Unattended-Upgrade::AutoFixInterruptedDpkg "true";
Unattended-Upgrade::MinimalSteps "true";
Unattended-Upgrade::Remove-Unused-Kernel-Packages "true";
Unattended-Upgrade::Remove-Unused-Dependencies "true";
Unattended-Upgrade::Automatic-Reboot "false";
Unattended-Upgrade::Automatic-Reboot-Time "03:00";
EOF
    
    # Activer les mises à jour automatiques
    echo 'APT::Periodic::Update-Package-Lists "1";' > /etc/apt/apt.conf.d/20auto-upgrades
    echo 'APT::Periodic::Unattended-Upgrade "1";' >> /etc/apt/apt.conf.d/20auto-upgrades
    
    log_success "Sécurité configurée"
}

# =====================================
# RAPPORT FINAL
# =====================================

generate_report() {
    log_section "GÉNÉRATION DU RAPPORT"
    
    REPORT_FILE="/root/vm-init-report.txt"
    
    cat > "$REPORT_FILE" << EOF
=====================================
RAPPORT D'INITIALISATION VM DEBIAN
=====================================
Date: $(date)
Hostname: $HOSTNAME
=====================================

CONFIGURATION RÉSEAU:
- Interface: $NETWORK_INTERFACE
- IP: $STATIC_IP
- Masque: $NETMASK
- Passerelle: $GATEWAY
- DNS1: $DNS1
- DNS2: $DNS2

CONFIGURATION DOCKER:
- Version: $(docker --version)
- Data Path: $DOCKER_DATA_PATH
- Compose: $(docker-compose --version)

CONFIGURATION DISQUE:
$(df -h | grep -E "^/|$DATA_MOUNT")

SERVICES ACTIFS:
- Docker: $(systemctl is-active docker)
- UFW: $(systemctl is-active ufw)
- Fail2ban: $(systemctl is-active fail2ban)
- SSH: $(systemctl is-active sshd)

SAUVEGARDES:
- Path: $BACKUP_PATH
- Schedule: $BACKUP_SCHEDULE

SÉCURITÉ:
- Firewall: Activé
- Fail2ban: Configuré
- SSH: Durci
- Updates: Automatiques

OUTILS INSTALLÉS:
- ctop: /usr/local/bin/ctop
- lazydocker: /usr/local/bin/lazydocker
- dive: /usr/local/bin/dive
- docker-health: /usr/local/bin/docker-health.sh
- backup-docker: /usr/local/bin/backup-docker.sh
- backup-system: /usr/local/bin/backup-system.sh
- restore-docker: /usr/local/bin/restore-docker.sh

COMMANDES UTILES:
- docker-health : État du système
- backup-now : Lancer un backup
- ctop : Monitoring Docker
- lazydocker : Interface Docker
- dive : Analyser une image

PROCHAINES ÉTAPES:
1. Changer le mot de passe root
2. Créer un utilisateur non-root
3. Configurer les clés SSH
4. Déployer vos applications Docker
5. Tester les sauvegardes

=====================================
INITIALISATION TERMINÉE AVEC SUCCÈS
=====================================
EOF
    
    cat "$REPORT_FILE"
    
    log_success "Rapport généré: $REPORT_FILE"
}

# =====================================
# FINALISATION
# =====================================

finalize() {
    log_section "FINALISATION"
    
    # Créer le flag de completion
    cat > "$COMPLETED_FLAG" << EOF
VM_INIT_COMPLETED=$(date)
HOSTNAME=$HOSTNAME
IP=$STATIC_IP
DOCKER_PATH=$DOCKER_DATA_PATH
EOF
    
    chmod 444 "$COMPLETED_FLAG"
    
    # Nettoyer
    apt-get autoremove -y
    apt-get autoclean -y
    
    # Message final
    echo ""
    echo -e "${GREEN}========================================${NC}"
    echo -e "${GREEN}    INITIALISATION TERMINÉE !${NC}"
    echo -e "${GREEN}========================================${NC}"
    echo ""
    echo -e "${CYAN}Informations importantes:${NC}"
    echo -e "  IP: ${YELLOW}$STATIC_IP${NC}"
    echo -e "  Hostname: ${YELLOW}$HOSTNAME${NC}"
    echo -e "  Docker: ${YELLOW}$DOCKER_DATA_PATH${NC}"
    echo -e "  Backups: ${YELLOW}$BACKUP_PATH${NC}"
    echo ""
    echo -e "${CYAN}Rapport complet: ${YELLOW}/root/vm-init-report.txt${NC}"
    echo ""
    echo -e "${YELLOW}⚠️  IMPORTANT:${NC}"
    echo "  1. Changez le mot de passe root"
    echo "  2. Créez un utilisateur non-root"
    echo "  3. Configurez les clés SSH"
    echo "  4. Testez les sauvegardes"
    echo ""
    echo -e "${GREEN}Redémarrage recommandé pour appliquer tous les changements${NC}"
    echo ""
    
    log_success "Initialisation complète!"
}

# =====================================
# FONCTION PRINCIPALE
# =====================================

main() {
    echo -e "${MAGENTA}"
    echo "╔══════════════════════════════════════════════════╗"
    echo "║     INITIALISATION VM DEBIAN POUR DOCKER        ║"
    echo "║            Configuration Automatique             ║"
    echo "╚══════════════════════════════════════════════════╝"
    echo -e "${NC}"
    
    # Exécution des étapes
    check_prerequisites
    configure_system
    configure_network
    configure_data_disk
    install_docker
    configure_docker
    configure_firewall
    configure_fail2ban
    configure_backups
    configure_monitoring
    optimize_vmware
    configure_security
    generate_report
    finalize
    
    # Proposition de redémarrage
    echo ""
    read -p "Voulez-vous redémarrer maintenant? (y/n): " -n 1 -r
    echo ""
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        log "Redémarrage dans 10 secondes..."
        sleep 10
        reboot
    fi
}

# =====================================
# EXÉCUTION
# =====================================

# Gestion des erreurs
trap 'log_error "Erreur ligne $LINENO"' ERR

# Lancer le script
main "$@"