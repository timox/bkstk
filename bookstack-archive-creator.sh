#!/bin/bash

# Script pour créer une archive complète de BookStack Docker
# avec support OIDC, migrations, backups et optimisations

set -e

# Variables
ARCHIVE_NAME="bookstack-docker-complete-$(date +%Y%m%d-%H%M%S).tar.gz"
TEMP_DIR="/tmp/bookstack-docker"
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${BLUE}📚 Création de l'archive BookStack Docker...${NC}"

# Nettoyer et créer le répertoire temporaire
rm -rf "$TEMP_DIR"
mkdir -p "$TEMP_DIR"/{data,backups,scripts,config,migrations}

# ========================================
# FICHIER 1: docker-compose.yml
# ========================================
cat > "$TEMP_DIR/docker-compose.yml" << 'EOF'
version: '3.8'

services:
  # Service MySQL/MariaDB
  bookstack_db:
    image: mariadb:${MARIADB_VERSION:-10.11}
    container_name: bookstack-db
    restart: unless-stopped
    environment:
      MYSQL_ROOT_PASSWORD: ${DB_ROOT_PASSWORD:-root_password}
      MYSQL_DATABASE: ${DB_DATABASE:-bookstack}
      MYSQL_USER: ${DB_USERNAME:-bookstack}
      MYSQL_PASSWORD: ${DB_PASSWORD:-bookstack_password}
      MYSQL_CHARACTER_SET: ${DB_CHARSET:-utf8mb4}
      MYSQL_COLLATION: ${DB_COLLATION:-utf8mb4_unicode_ci}
      # Optimisations MySQL
      MYSQL_INITDB_SKIP_TZINFO: 1
      MYSQL_AUTO_UPGRADE: 1
    command: [
      '--character-set-server=${DB_CHARSET:-utf8mb4}',
      '--collation-server=${DB_COLLATION:-utf8mb4_unicode_ci}',
      '--default-authentication-plugin=mysql_native_password',
      '--max_connections=${DB_MAX_CONNECTIONS:-200}',
      '--innodb_buffer_pool_size=${DB_BUFFER_POOL_SIZE:-256M}',
      '--innodb_log_file_size=${DB_LOG_FILE_SIZE:-64M}',
      '--innodb_flush_log_at_trx_commit=${DB_FLUSH_LOG:-2}',
      '--innodb_flush_method=O_DIRECT',
      '--innodb_file_per_table=1',
      '--innodb_io_capacity=${DB_IO_CAPACITY:-200}',
      '--innodb_io_capacity_max=${DB_IO_CAPACITY_MAX:-2000}',
      '--query_cache_size=${DB_QUERY_CACHE_SIZE:-16M}',
      '--query_cache_type=${DB_QUERY_CACHE_TYPE:-1}',
      '--slow_query_log=${DB_SLOW_QUERY_LOG:-1}',
      '--long_query_time=${DB_LONG_QUERY_TIME:-2}'
    ]
    volumes:
      - mysql_data:/var/lib/mysql
      - ./backups/mysql:/backups
      - ./migrations:/migrations
    networks:
      - bookstack_network
    healthcheck:
      test: ["CMD", "mysqladmin", "ping", "-h", "localhost", "-u", "root", "-p${DB_ROOT_PASSWORD:-root_password}"]
      interval: 10s
      timeout: 5s
      retries: 5

  # Service BookStack
  bookstack:
    image: lscr.io/linuxserver/bookstack:${BOOKSTACK_VERSION:-latest}
    container_name: bookstack-app
    restart: unless-stopped
    depends_on:
      bookstack_db:
        condition: service_healthy
    environment:
      # Configuration de base
      PUID: ${PUID:-1000}
      PGID: ${PGID:-1000}
      TZ: ${TZ:-Europe/Paris}
      
      # URL de l'application
      APP_URL: ${APP_URL:-http://localhost:8080}
      APP_ENV: ${APP_ENV:-production}
      APP_DEBUG: ${APP_DEBUG:-false}
      APP_KEY: ${APP_KEY:-SomeRandomStringWith32Characters}
      APP_LANG: ${APP_LANG:-fr}
      APP_AUTO_LANG_PUBLIC: ${APP_AUTO_LANG_PUBLIC:-true}
      APP_THEME: ${APP_THEME:-default}
      APP_DEFAULT_DARK_MODE: ${APP_DEFAULT_DARK_MODE:-false}
      
      # Base de données
      DB_HOST: bookstack_db
      DB_PORT: 3306
      DB_DATABASE: ${DB_DATABASE:-bookstack}
      DB_USERNAME: ${DB_USERNAME:-bookstack}
      DB_PASSWORD: ${DB_PASSWORD:-bookstack_password}
      
      # Configuration Mail
      MAIL_DRIVER: ${MAIL_DRIVER:-smtp}
      MAIL_HOST: ${MAIL_HOST:-}
      MAIL_PORT: ${MAIL_PORT:-587}
      MAIL_USERNAME: ${MAIL_USERNAME:-}
      MAIL_PASSWORD: ${MAIL_PASSWORD:-}
      MAIL_ENCRYPTION: ${MAIL_ENCRYPTION:-tls}
      MAIL_FROM: ${MAIL_FROM:-bookstack@example.com}
      MAIL_FROM_NAME: ${MAIL_FROM_NAME:-BookStack}
      
      # Cache et Session
      CACHE_DRIVER: ${CACHE_DRIVER:-redis}
      SESSION_DRIVER: ${SESSION_DRIVER:-redis}
      SESSION_LIFETIME: ${SESSION_LIFETIME:-120}
      SESSION_COOKIE_NAME: ${SESSION_COOKIE_NAME:-bookstack_session}
      SESSION_SECURE_COOKIE: ${SESSION_SECURE_COOKIE:-false}
      
      # Redis
      REDIS_HOST: ${REDIS_HOST:-redis}
      REDIS_PORT: ${REDIS_PORT:-6379}
      REDIS_PASSWORD: ${REDIS_PASSWORD:-}
      REDIS_DB: ${REDIS_DB:-0}
      
      # Queue
      QUEUE_CONNECTION: ${QUEUE_CONNECTION:-redis}
      
      # Stockage
      STORAGE_TYPE: ${STORAGE_TYPE:-local}
      STORAGE_IMAGE_TYPE: ${STORAGE_IMAGE_TYPE:-local}
      STORAGE_ATTACHMENT_TYPE: ${STORAGE_ATTACHMENT_TYPE:-local}
      
      # S3 (optionnel)
      STORAGE_S3_KEY: ${STORAGE_S3_KEY:-}
      STORAGE_S3_SECRET: ${STORAGE_S3_SECRET:-}
      STORAGE_S3_REGION: ${STORAGE_S3_REGION:-}
      STORAGE_S3_BUCKET: ${STORAGE_S3_BUCKET:-}
      STORAGE_S3_ENDPOINT: ${STORAGE_S3_ENDPOINT:-}
      
      # Authentification - OIDC
      AUTH_METHOD: ${AUTH_METHOD:-standard}
      OIDC_NAME: ${OIDC_NAME:-SSO}
      OIDC_DISPLAY_NAME_CLAIMS: ${OIDC_DISPLAY_NAME_CLAIMS:-name}
      OIDC_CLIENT_ID: ${OIDC_CLIENT_ID:-}
      OIDC_CLIENT_SECRET: ${OIDC_CLIENT_SECRET:-}
      OIDC_ISSUER: ${OIDC_ISSUER:-}
      OIDC_ISSUER_DISCOVER: ${OIDC_ISSUER_DISCOVER:-true}
      OIDC_PUBLIC_KEY: ${OIDC_PUBLIC_KEY:-}
      OIDC_AUTH_ENDPOINT: ${OIDC_AUTH_ENDPOINT:-}
      OIDC_TOKEN_ENDPOINT: ${OIDC_TOKEN_ENDPOINT:-}
      OIDC_USERINFO_ENDPOINT: ${OIDC_USERINFO_ENDPOINT:-}
      OIDC_ADDITIONAL_SCOPES: ${OIDC_ADDITIONAL_SCOPES:-}
      OIDC_DUMP_USER_DETAILS: ${OIDC_DUMP_USER_DETAILS:-false}
      OIDC_USER_TO_GROUPS: ${OIDC_USER_TO_GROUPS:-false}
      OIDC_GROUPS_CLAIM: ${OIDC_GROUPS_CLAIM:-groups}
      OIDC_REMOVE_FROM_GROUPS: ${OIDC_REMOVE_FROM_GROUPS:-false}
      OIDC_EXTERNAL_ID_CLAIM: ${OIDC_EXTERNAL_ID_CLAIM:-sub}
      OIDC_EMAIL_CLAIM: ${OIDC_EMAIL_CLAIM:-email}
      OIDC_DISPLAY_NAME_CLAIMS: ${OIDC_DISPLAY_NAME_CLAIMS:-name}
      OIDC_END_SESSION_ENDPOINT: ${OIDC_END_SESSION_ENDPOINT:-}
      
      # LDAP (optionnel)
      LDAP_SERVER: ${LDAP_SERVER:-}
      LDAP_BASE_DN: ${LDAP_BASE_DN:-}
      LDAP_DN: ${LDAP_DN:-}
      LDAP_PASS: ${LDAP_PASS:-}
      LDAP_USER_FILTER: ${LDAP_USER_FILTER:-}
      LDAP_VERSION: ${LDAP_VERSION:-3}
      LDAP_TLS_INSECURE: ${LDAP_TLS_INSECURE:-false}
      LDAP_ID_ATTRIBUTE: ${LDAP_ID_ATTRIBUTE:-uid}
      LDAP_EMAIL_ATTRIBUTE: ${LDAP_EMAIL_ATTRIBUTE:-mail}
      LDAP_DISPLAY_NAME_ATTRIBUTE: ${LDAP_DISPLAY_NAME_ATTRIBUTE:-cn}
      LDAP_THUMBNAIL_ATTRIBUTE: ${LDAP_THUMBNAIL_ATTRIBUTE:-}
      LDAP_USER_TO_GROUPS: ${LDAP_USER_TO_GROUPS:-false}
      LDAP_GROUP_ATTRIBUTE: ${LDAP_GROUP_ATTRIBUTE:-memberOf}
      LDAP_REMOVE_FROM_GROUPS: ${LDAP_REMOVE_FROM_GROUPS:-false}
      
      # SAML2 (optionnel)
      SAML2_NAME: ${SAML2_NAME:-}
      SAML2_EMAIL_ATTRIBUTE: ${SAML2_EMAIL_ATTRIBUTE:-}
      SAML2_DISPLAY_NAME_ATTRIBUTES: ${SAML2_DISPLAY_NAME_ATTRIBUTES:-}
      SAML2_EXTERNAL_ID_ATTRIBUTE: ${SAML2_EXTERNAL_ID_ATTRIBUTE:-}
      SAML2_IDP_ENTITYID: ${SAML2_IDP_ENTITYID:-}
      SAML2_IDP_SSO: ${SAML2_IDP_SSO:-}
      SAML2_IDP_SLO: ${SAML2_IDP_SLO:-}
      SAML2_IDP_x509: ${SAML2_IDP_x509:-}
      SAML2_ONELOGIN_OVERRIDES: ${SAML2_ONELOGIN_OVERRIDES:-}
      SAML2_DUMP_USER_DETAILS: ${SAML2_DUMP_USER_DETAILS:-false}
      SAML2_AUTOLOAD_METADATA: ${SAML2_AUTOLOAD_METADATA:-false}
      SAML2_IDP_METADATA_URL: ${SAML2_IDP_METADATA_URL:-}
      SAML2_USER_TO_GROUPS: ${SAML2_USER_TO_GROUPS:-false}
      SAML2_GROUP_ATTRIBUTE: ${SAML2_GROUP_ATTRIBUTE:-}
      SAML2_REMOVE_FROM_GROUPS: ${SAML2_REMOVE_FROM_GROUPS:-false}
      
      # Sécurité
      ALLOWED_IFRAME_HOSTS: ${ALLOWED_IFRAME_HOSTS:-}
      ALLOWED_SSR_HOSTS: ${ALLOWED_SSR_HOSTS:-}
      ALLOW_ROBOTS: ${ALLOW_ROBOTS:-false}
      ALLOW_EMAIL_CONFIRMATION_BYPASS: ${ALLOW_EMAIL_CONFIRMATION_BYPASS:-false}
      DISABLE_EXTERNAL_SERVICES: ${DISABLE_EXTERNAL_SERVICES:-false}
      LOG_FAILED_LOGIN_MESSAGE: ${LOG_FAILED_LOGIN_MESSAGE:-false}
      LOG_FAILED_LOGIN_CHANNEL: ${LOG_FAILED_LOGIN_CHANNEL:-errorlog}
      
      # Fonctionnalités
      ALLOW_CONTENT_SCRIPTS: ${ALLOW_CONTENT_SCRIPTS:-false}
      FILE_UPLOAD_SIZE_LIMIT: ${FILE_UPLOAD_SIZE_LIMIT:-50}
      REVISION_LIMIT: ${REVISION_LIMIT:-100}
      RECYCLE_BIN_LIFETIME: ${RECYCLE_BIN_LIFETIME:-30}
      API_DEFAULT_ITEM_COUNT: ${API_DEFAULT_ITEM_COUNT:-100}
      API_MAX_ITEM_COUNT: ${API_MAX_ITEM_COUNT:-500}
      API_REQUESTS_PER_MIN: ${API_REQUESTS_PER_MIN:-180}
      
      # Webhook
      WEBHOOK_TIMEOUT: ${WEBHOOK_TIMEOUT:-3}
      WEBHOOK_MAX_RETRIES: ${WEBHOOK_MAX_RETRIES:-1}
      SSR_TIMEOUT: ${SSR_TIMEOUT:-3}
      
      # PDF
      EXPORT_PAGE_SIZE: ${EXPORT_PAGE_SIZE:-a4}
      WKHTMLTOPDF: ${WKHTMLTOPDF:-/usr/bin/wkhtmltopdf}
      ALLOW_UNTRUSTED_SERVER_FETCHING: ${ALLOW_UNTRUSTED_SERVER_FETCHING:-false}
      
      # Drawio
      DRAWIO_HOST: ${DRAWIO_HOST:-}
      PLANTUML_URL: ${PLANTUML_URL:-}
      KROKI_URL: ${KROKI_URL:-}
      
      # Avatar
      AVATAR_URL: ${AVATAR_URL:-}
      
      # Logs
      LOG_CHANNEL: ${LOG_CHANNEL:-daily}
      LOG_LEVEL: ${LOG_LEVEL:-warning}
      MAINTENANCE_MODE: ${MAINTENANCE_MODE:-false}
      MAINTENANCE_MODE_MESSAGE: ${MAINTENANCE_MODE_MESSAGE:-}
      
      # Autres
      APP_VIEWS_BOOKS: ${APP_VIEWS_BOOKS:-grid}
      APP_VIEWS_BOOKSHELVES: ${APP_VIEWS_BOOKSHELVES:-grid}
      APP_VIEWS_BOOKSHELF: ${APP_VIEWS_BOOKSHELF:-grid}
      APP_HOMEPAGE_TYPE: ${APP_HOMEPAGE_TYPE:-default}
      APP_HOMEPAGE: ${APP_HOMEPAGE:-}
      APP_FOOTER_LINKS: ${APP_FOOTER_LINKS:-}
      
    volumes:
      - bookstack_data:/config
      - ./data/uploads:/config/www/uploads
      - ./data/storage:/config/www/storage
      - ./data/themes:/config/www/themes/custom
      - ./data/public:/config/www/public/uploads
      - ./backups:/backups
      - ./migrations:/migrations
    networks:
      - bookstack_network
    ports:
      - "${HTTP_PORT:-8080}:80"
      - "${HTTPS_PORT:-8443}:443"
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost/login"]
      interval: 30s
      timeout: 10s
      retries: 3

  # Service Redis pour cache et sessions
  redis:
    image: redis:${REDIS_VERSION:-7-alpine}
    container_name: bookstack-redis
    restart: unless-stopped
    command: [
      "redis-server",
      "--maxmemory", "${REDIS_MAXMEMORY:-128mb}",
      "--maxmemory-policy", "${REDIS_MAXMEMORY_POLICY:-allkeys-lru}",
      "--save", "${REDIS_SAVE:-900 1 300 10 60 10000}",
      "--appendonly", "${REDIS_APPENDONLY:-yes}"
    ]
    volumes:
      - redis_data:/data
    networks:
      - bookstack_network
    healthcheck:
      test: ["CMD", "redis-cli", "ping"]
      interval: 10s
      timeout: 5s
      retries: 5

  # Service de backup automatique (optionnel)
  backup:
    image: alpine:latest
    container_name: bookstack-backup
    profiles:
      - backup
    depends_on:
      - bookstack
      - bookstack_db
    volumes:
      - bookstack_data:/bookstack:ro
      - mysql_data:/mysql:ro
      - ./backups:/backups
      - ./scripts:/scripts:ro
    entrypoint: ["/scripts/backup.sh"]
    environment:
      BACKUP_SCHEDULE: ${BACKUP_SCHEDULE:-0 2 * * *}
      BACKUP_RETENTION_DAYS: ${BACKUP_RETENTION_DAYS:-30}
      BACKUP_ENCRYPTION: ${BACKUP_ENCRYPTION:-false}
      BACKUP_ENCRYPTION_KEY: ${BACKUP_ENCRYPTION_KEY:-}

  # Service de monitoring (optionnel)
  prometheus:
    image: prom/prometheus:latest
    container_name: bookstack-prometheus
    profiles:
      - monitoring
    volumes:
      - ./config/prometheus.yml:/etc/prometheus/prometheus.yml:ro
      - prometheus_data:/prometheus
    command:
      - '--config.file=/etc/prometheus/prometheus.yml'
      - '--storage.tsdb.path=/prometheus'
    networks:
      - bookstack_network
    ports:
      - "9090:9090"

  # Exporteur MySQL pour Prometheus (optionnel)
  mysql_exporter:
    image: prom/mysqld-exporter:latest
    container_name: bookstack-mysql-exporter
    profiles:
      - monitoring
    environment:
      DATA_SOURCE_NAME: "exporter:${DB_PASSWORD:-bookstack_password}@(bookstack_db:3306)/"
    depends_on:
      - bookstack_db
    networks:
      - bookstack_network
    ports:
      - "9104:9104"

  # Service Drawio (optionnel)
  drawio:
    image: jgraph/drawio:latest
    container_name: bookstack-drawio
    profiles:
      - drawio
    networks:
      - bookstack_network
    ports:
      - "8081:8080"
    environment:
      DRAWIO_SELF_CONTAINED: 1
      DRAWIO_VIEWER_URL: ${APP_URL:-http://localhost:8080}

  # Service PlantUML (optionnel)
  plantuml:
    image: plantuml/plantuml-server:latest
    container_name: bookstack-plantuml
    profiles:
      - plantuml
    networks:
      - bookstack_network
    ports:
      - "8082:8080"

networks:
  bookstack_network:
    driver: bridge
    ipam:
      config:
        - subnet: 172.21.0.0/24

volumes:
  bookstack_data:
  mysql_data:
  redis_data:
  prometheus_data:
EOF

# ========================================
# FICHIER 2: .env.example
# ========================================
cat > "$TEMP_DIR/.env.example" << 'EOF'
# =====================================================
# CONFIGURATION BOOKSTACK DOCKER
# =====================================================
# Copier ce fichier en .env et modifier les valeurs
# =====================================================

# =====================================
# VERSIONS DES SERVICES
# =====================================
BOOKSTACK_VERSION=latest        # Version BookStack (latest, 23.12, 23.10, etc.)
MARIADB_VERSION=10.11           # Version MariaDB
REDIS_VERSION=7-alpine          # Version Redis

# =====================================
# CONFIGURATION SYSTÈME
# =====================================
PUID=1000                       # User ID
PGID=1000                       # Group ID
TZ=Europe/Paris                 # Timezone

# =====================================
# CONFIGURATION APPLICATION
# =====================================
APP_URL=http://localhost:8080   # URL publique de BookStack
APP_ENV=production              # production, local, development
APP_DEBUG=false                 # Mode debug (true/false)
APP_KEY=base64:CHANGEME32CHARACTERSCHANGEME32CH  # Clé de 32 caractères (générer avec: openssl rand -base64 32)
APP_LANG=fr                     # Langue par défaut
APP_AUTO_LANG_PUBLIC=true      # Détection auto de la langue
APP_THEME=default               # Thème (default, dark, custom)
APP_DEFAULT_DARK_MODE=false    # Mode sombre par défaut

# =====================================
# CONFIGURATION BASE DE DONNÉES
# =====================================
DB_ROOT_PASSWORD=root_password_secure_123!
DB_DATABASE=bookstack
DB_USERNAME=bookstack
DB_PASSWORD=bookstack_password_secure_456!
DB_CHARSET=utf8mb4
DB_COLLATION=utf8mb4_unicode_ci

# Optimisations MySQL
DB_MAX_CONNECTIONS=200
DB_BUFFER_POOL_SIZE=256M       # Ajuster selon RAM disponible
DB_LOG_FILE_SIZE=64M
DB_FLUSH_LOG=2                 # 1=chaque transaction, 2=chaque seconde
DB_IO_CAPACITY=200
DB_IO_CAPACITY_MAX=2000
DB_QUERY_CACHE_SIZE=16M
DB_QUERY_CACHE_TYPE=1          # 0=OFF, 1=ON, 2=DEMAND
DB_SLOW_QUERY_LOG=1
DB_LONG_QUERY_TIME=2

# =====================================
# CONFIGURATION MAIL
# =====================================
MAIL_DRIVER=smtp
MAIL_HOST=smtp.gmail.com
MAIL_PORT=587
MAIL_USERNAME=
MAIL_PASSWORD=
MAIL_ENCRYPTION=tls
MAIL_FROM=bookstack@example.com
MAIL_FROM_NAME=BookStack

# =====================================
# CONFIGURATION REDIS (CACHE & SESSIONS)
# =====================================
CACHE_DRIVER=redis              # file, redis, memcached, array
SESSION_DRIVER=redis            # file, cookie, database, redis
SESSION_LIFETIME=120            # Minutes
SESSION_COOKIE_NAME=bookstack_session
SESSION_SECURE_COOKIE=false    # true si HTTPS
REDIS_HOST=redis
REDIS_PORT=6379
REDIS_PASSWORD=
REDIS_DB=0
REDIS_MAXMEMORY=128mb
REDIS_MAXMEMORY_POLICY=allkeys-lru
REDIS_APPENDONLY=yes
QUEUE_CONNECTION=redis

# =====================================
# CONFIGURATION STOCKAGE
# =====================================
STORAGE_TYPE=local              # local, s3
STORAGE_IMAGE_TYPE=local        # local, s3
STORAGE_ATTACHMENT_TYPE=local   # local, s3
FILE_UPLOAD_SIZE_LIMIT=50       # MB

# Configuration S3 (si utilisé)
STORAGE_S3_KEY=
STORAGE_S3_SECRET=
STORAGE_S3_REGION=eu-west-1
STORAGE_S3_BUCKET=
STORAGE_S3_ENDPOINT=

# =====================================
# AUTHENTIFICATION - MÉTHODE
# =====================================
AUTH_METHOD=standard            # standard, oidc, ldap, saml2

# =====================================
# CONFIGURATION OIDC (OpenID Connect)
# =====================================
OIDC_NAME=SSO
OIDC_CLIENT_ID=bookstack
OIDC_CLIENT_SECRET=
OIDC_ISSUER=https://auth.example.com/realms/main
OIDC_ISSUER_DISCOVER=true      # Auto-découverte des endpoints
OIDC_PUBLIC_KEY=
OIDC_AUTH_ENDPOINT=
OIDC_TOKEN_ENDPOINT=
OIDC_USERINFO_ENDPOINT=
OIDC_END_SESSION_ENDPOINT=
OIDC_ADDITIONAL_SCOPES=
OIDC_DUMP_USER_DETAILS=false   # Debug: affiche les infos utilisateur
OIDC_USER_TO_GROUPS=true       # Synchroniser les groupes
OIDC_GROUPS_CLAIM=groups       # Claim contenant les groupes
OIDC_REMOVE_FROM_GROUPS=false  # Retirer des groupes non présents dans OIDC
OIDC_EXTERNAL_ID_CLAIM=sub     # Identifiant unique
OIDC_EMAIL_CLAIM=email
OIDC_DISPLAY_NAME_CLAIMS=name

# =====================================
# CONFIGURATION LDAP
# =====================================
LDAP_SERVER=ldap://ldap.example.com:389
LDAP_BASE_DN=dc=example,dc=com
LDAP_DN=cn=admin,dc=example,dc=com
LDAP_PASS=
LDAP_USER_FILTER=(&(uid={user}))
LDAP_VERSION=3
LDAP_TLS_INSECURE=false
LDAP_ID_ATTRIBUTE=uid
LDAP_EMAIL_ATTRIBUTE=mail
LDAP_DISPLAY_NAME_ATTRIBUTE=cn
LDAP_THUMBNAIL_ATTRIBUTE=
LDAP_USER_TO_GROUPS=false
LDAP_GROUP_ATTRIBUTE=memberOf
LDAP_REMOVE_FROM_GROUPS=false

# =====================================
# CONFIGURATION SAML2
# =====================================
SAML2_NAME=SAML SSO
SAML2_EMAIL_ATTRIBUTE=email
SAML2_DISPLAY_NAME_ATTRIBUTES=name
SAML2_EXTERNAL_ID_ATTRIBUTE=uid
SAML2_IDP_ENTITYID=
SAML2_IDP_SSO=
SAML2_IDP_SLO=
SAML2_IDP_x509=
SAML2_DUMP_USER_DETAILS=false
SAML2_AUTOLOAD_METADATA=false
SAML2_IDP_METADATA_URL=
SAML2_USER_TO_GROUPS=false
SAML2_GROUP_ATTRIBUTE=
SAML2_REMOVE_FROM_GROUPS=false

# =====================================
# SÉCURITÉ
# =====================================
ALLOWED_IFRAME_HOSTS=
ALLOWED_SSR_HOSTS=*
ALLOW_ROBOTS=false
ALLOW_CONTENT_SCRIPTS=false
ALLOW_EMAIL_CONFIRMATION_BYPASS=false
DISABLE_EXTERNAL_SERVICES=false
LOG_FAILED_LOGIN_MESSAGE=false
LOG_FAILED_LOGIN_CHANNEL=errorlog
ALLOW_UNTRUSTED_SERVER_FETCHING=false

# =====================================
# FONCTIONNALITÉS
# =====================================
REVISION_LIMIT=100              # Nombre de révisions conservées
RECYCLE_BIN_LIFETIME=30         # Jours avant suppression définitive
API_DEFAULT_ITEM_COUNT=100
API_MAX_ITEM_COUNT=500
API_REQUESTS_PER_MIN=180
WEBHOOK_TIMEOUT=3
WEBHOOK_MAX_RETRIES=1
SSR_TIMEOUT=3

# =====================================
# EXPORT PDF
# =====================================
EXPORT_PAGE_SIZE=a4             # a4, letter, legal
WKHTMLTOPDF=/usr/bin/wkhtmltopdf

# =====================================
# INTÉGRATIONS
# =====================================
DRAWIO_HOST=                    # URL du serveur draw.io
PLANTUML_URL=                   # URL du serveur PlantUML
KROKI_URL=                      # URL du serveur Kroki
AVATAR_URL=                     # URL service avatar (ex: Gravatar)

# =====================================
# LOGS
# =====================================
LOG_CHANNEL=daily               # single, daily, slack, syslog
LOG_LEVEL=warning              # debug, info, notice, warning, error, critical

# =====================================
# INTERFACE
# =====================================
APP_VIEWS_BOOKS=grid           # grid, list
APP_VIEWS_BOOKSHELVES=grid    # grid, list
APP_VIEWS_BOOKSHELF=grid      # grid, list
APP_HOMEPAGE_TYPE=default      # default, books, bookshelves, custom
APP_HOMEPAGE=
APP_FOOTER_LINKS=

# =====================================
# MAINTENANCE
# =====================================
MAINTENANCE_MODE=false
MAINTENANCE_MODE_MESSAGE=Site en maintenance, retour prévu à 10h

# =====================================
# PORTS
# =====================================
HTTP_PORT=8080
HTTPS_PORT=8443

# =====================================
# BACKUP
# =====================================
BACKUP_SCHEDULE=0 2 * * *      # Cron schedule
BACKUP_RETENTION_DAYS=30       # Jours de rétention
BACKUP_ENCRYPTION=false        # Chiffrer les backups
BACKUP_ENCRYPTION_KEY=         # Clé de chiffrement

# =====================================
# MIGRATION DONNÉES EXISTANTES
# =====================================
MIGRATION_ENABLED=false         # Activer la migration au démarrage
MIGRATION_SOURCE_PATH=          # Chemin vers les données source
MIGRATION_SOURCE_DB_HOST=       # Host DB source
MIGRATION_SOURCE_DB_NAME=       # Nom DB source
MIGRATION_SOURCE_DB_USER=       # User DB source
MIGRATION_SOURCE_DB_PASS=       # Pass DB source
EOF

# ========================================
# FICHIER 3: scripts/backup.sh
# ========================================
cat > "$TEMP_DIR/scripts/backup.sh" << 'EOF'
#!/bin/bash

# Script de sauvegarde automatique BookStack
set -e

# Configuration
BACKUP_DIR="/backups"
DATE=$(date +%Y%m%d_%H%M%S)
BACKUP_PREFIX="bookstack_backup"
RETENTION_DAYS=${BACKUP_RETENTION_DAYS:-30}

# Couleurs
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

log_info() { echo -e "${BLUE}[BACKUP INFO]${NC} $(date '+%Y-%m-%d %H:%M:%S') - $1"; }
log_success() { echo -e "${GREEN}[BACKUP SUCCESS]${NC} $(date '+%Y-%m-%d %H:%M:%S') - $1"; }
log_error() { echo -e "${RED}[BACKUP ERROR]${NC} $(date '+%Y-%m-%d %H:%M:%S') - $1"; }

# Fonction de backup MySQL
backup_database() {
    log_info "Sauvegarde de la base de données..."
    
    DB_BACKUP_FILE="${BACKUP_DIR}/db/${BACKUP_PREFIX}_db_${DATE}.sql"
    mkdir -p "${BACKUP_DIR}/db"
    
    # Dump MySQL
    mysqldump \
        -h bookstack_db \
        -u ${DB_USERNAME:-bookstack} \
        -p${DB_PASSWORD:-bookstack_password} \
        --single-transaction \
        --quick \
        --lock-tables=false \
        --databases ${DB_DATABASE:-bookstack} \
        --add-drop-database \
        --routines \
        --triggers \
        --events \
        > "${DB_BACKUP_FILE}"
    
    # Compression
    gzip "${DB_BACKUP_FILE}"
    log_success "Base de données sauvegardée: ${DB_BACKUP_FILE}.gz"
}

# Fonction de backup des fichiers
backup_files() {
    log_info "Sauvegarde des fichiers BookStack..."
    
    FILES_BACKUP_FILE="${BACKUP_DIR}/files/${BACKUP_PREFIX}_files_${DATE}.tar.gz"
    mkdir -p "${BACKUP_DIR}/files"
    
    # Archive des fichiers
    tar -czf "${FILES_BACKUP_FILE}" \
        -C /config/www \
        uploads \
        storage/uploads \
        public/uploads \
        .env \
        2>/dev/null || true
    
    log_success "Fichiers sauvegardés: ${FILES_BACKUP_FILE}"
}

# Fonction de backup complet
backup_complete() {
    log_info "Création d'un backup complet..."
    
    COMPLETE_BACKUP_FILE="${BACKUP_DIR}/complete/${BACKUP_PREFIX}_complete_${DATE}.tar"
    mkdir -p "${BACKUP_DIR}/complete"
    
    # Créer un backup temporaire
    TEMP_DIR="/tmp/backup_${DATE}"
    mkdir -p "${TEMP_DIR}"
    
    # Copier tous les éléments
    backup_database
    backup_files
    
    # Créer l'archive complète
    tar -cf "${COMPLETE_BACKUP_FILE}" \
        -C "${BACKUP_DIR}" \
        "db/${BACKUP_PREFIX}_db_${DATE}.sql.gz" \
        "files/${BACKUP_PREFIX}_files_${DATE}.tar.gz"
    
    # Compression
    gzip "${COMPLETE_BACKUP_FILE}"
    
    # Chiffrement si activé
    if [ "${BACKUP_ENCRYPTION}" = "true" ] && [ ! -z "${BACKUP_ENCRYPTION_KEY}" ]; then
        log_info "Chiffrement du backup..."
        openssl enc -aes-256-cbc -salt \
            -in "${COMPLETE_BACKUP_FILE}.gz" \
            -out "${COMPLETE_BACKUP_FILE}.gz.enc" \
            -k "${BACKUP_ENCRYPTION_KEY}"
        rm "${COMPLETE_BACKUP_FILE}.gz"
        log_success "Backup chiffré: ${COMPLETE_BACKUP_FILE}.gz.enc"
    else
        log_success "Backup complet créé: ${COMPLETE_BACKUP_FILE}.gz"
    fi
    
    # Nettoyage
    rm -rf "${TEMP_DIR}"
}

# Fonction de nettoyage des anciens backups
cleanup_old_backups() {
    log_info "Nettoyage des backups de plus de ${RETENTION_DAYS} jours..."
    
    # Nettoyer les backups DB
    find "${BACKUP_DIR}/db" -name "${BACKUP_PREFIX}_db_*.sql.gz" -type f -mtime +${RETENTION_DAYS} -delete 2>/dev/null || true
    
    # Nettoyer les backups fichiers
    find "${BACKUP_DIR}/files" -name "${BACKUP_PREFIX}_files_*.tar.gz" -type f -mtime +${RETENTION_DAYS} -delete 2>/dev/null || true
    
    # Nettoyer les backups complets
    find "${BACKUP_DIR}/complete" -name "${BACKUP_PREFIX}_complete_*.tar.gz*" -type f -mtime +${RETENTION_DAYS} -delete 2>/dev/null || true
    
    log_success "Nettoyage terminé"
}

# Fonction de vérification du backup
verify_backup() {
    log_info "Vérification du dernier backup..."
    
    # Vérifier le dernier backup DB
    LAST_DB_BACKUP=$(ls -t "${BACKUP_DIR}/db/${BACKUP_PREFIX}_db_"*.sql.gz 2>/dev/null | head -1)
    if [ -f "${LAST_DB_BACKUP}" ]; then
        SIZE=$(du -h "${LAST_DB_BACKUP}" | cut -f1)
        log_success "Dernier backup DB: $(basename ${LAST_DB_BACKUP}) (${SIZE})"
        
        # Test d'intégrité
        if gunzip -t "${LAST_DB_BACKUP}" 2>/dev/null; then
            log_success "Intégrité du backup DB vérifiée"
        else
            log_error "Backup DB corrompu!"
            return 1
        fi
    else
        log_error "Aucun backup DB trouvé"
        return 1
    fi
    
    # Vérifier le dernier backup fichiers
    LAST_FILES_BACKUP=$(ls -t "${BACKUP_DIR}/files/${BACKUP_PREFIX}_files_"*.tar.gz 2>/dev/null | head -1)
    if [ -f "${LAST_FILES_BACKUP}" ]; then
        SIZE=$(du -h "${LAST_FILES_BACKUP}" | cut -f1)
        log_success "Dernier backup fichiers: $(basename ${LAST_FILES_BACKUP}) (${SIZE})"
        
        # Test d'intégrité
        if tar -tzf "${LAST_FILES_BACKUP}" >/dev/null 2>&1; then
            log_success "Intégrité du backup fichiers vérifiée"
        else
            log_error "Backup fichiers corrompu!"
            return 1
        fi
    else
        log_error "Aucun backup fichiers trouvé"
        return 1
    fi
}

# Fonction principale
main() {
    log_info "=== Démarrage du backup BookStack ==="
    
    # Créer les répertoires si nécessaire
    mkdir -p "${BACKUP_DIR}"/{db,files,complete}
    
    # Effectuer le backup
    backup_complete
    
    # Nettoyer les anciens backups
    cleanup_old_backups
    
    # Vérifier le backup
    verify_backup
    
    # Statistiques
    log_info "=== Statistiques des backups ==="
    log_info "Backups DB: $(ls -1 ${BACKUP_DIR}/db/*.gz 2>/dev/null | wc -l)"
    log_info "Backups fichiers: $(ls -1 ${BACKUP_DIR}/files/*.tar.gz 2>/dev/null | wc -l)"
    log_info "Backups complets: $(ls -1 ${BACKUP_DIR}/complete/*.gz* 2>/dev/null | wc -l)"
    log_info "Espace utilisé: $(du -sh ${BACKUP_DIR} | cut -f1)"
    
    log_success "=== Backup terminé avec succès ==="
}

# Gestion du mode cron ou manuel
if [ "$1" = "cron" ]; then
    # Mode cron avec schedule
    log_info "Mode CRON activé avec schedule: ${BACKUP_SCHEDULE}"
    
    # Installer cron
    apk add --no-cache dcron
    
    # Créer le crontab
    echo "${BACKUP_SCHEDULE} /scripts/backup.sh" > /etc/crontabs/root
    
    # Démarrer cron
    crond -f
else
    # Exécution manuelle
    main
fi
EOF

chmod +x "$TEMP_DIR/scripts/backup.sh"

# ========================================
# FICHIER 4: scripts/restore.sh
# ========================================
cat > "$TEMP_DIR/scripts/restore.sh" << 'EOF'
#!/bin/bash

# Script de restauration BookStack
set -e

# Configuration
BACKUP_DIR="/backups"
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${BLUE}[RESTORE INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[RESTORE SUCCESS]${NC} $1"; }
log_error() { echo -e "${RED}[RESTORE ERROR]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[RESTORE WARNING]${NC} $1"; }

# Fonction pour lister les backups disponibles
list_backups() {
    echo -e "${BLUE}=== Backups disponibles ===${NC}"
    echo ""
    
    echo "Backups complets:"
    ls -lh "${BACKUP_DIR}/complete/"*.gz* 2>/dev/null || echo "  Aucun backup complet"
    echo ""
    
    echo "Backups base de données:"
    ls -lh "${BACKUP_DIR}/db/"*.gz 2>/dev/null || echo "  Aucun backup DB"
    echo ""
    
    echo "Backups fichiers:"
    ls -lh "${BACKUP_DIR}/files/"*.tar.gz 2>/dev/null || echo "  Aucun backup fichiers"
}

# Fonction de restauration DB
restore_database() {
    local DB_BACKUP_FILE=$1
    
    log_info "Restauration de la base de données depuis: ${DB_BACKUP_FILE}"
    
    # Décompression
    if [[ "${DB_BACKUP_FILE}" == *.gz ]]; then
        gunzip -c "${DB_BACKUP_FILE}" | mysql \
            -h bookstack_db \
            -u root \
            -p${DB_ROOT_PASSWORD:-root_password} \
            ${DB_DATABASE:-bookstack}
    else
        mysql \
            -h bookstack_db \
            -u root \
            -p${DB_ROOT_PASSWORD:-root_password} \
            ${DB_DATABASE:-bookstack} < "${DB_BACKUP_FILE}"
    fi
    
    log_success "Base de données restaurée"
}

# Fonction de restauration des fichiers
restore_files() {
    local FILES_BACKUP_FILE=$1
    
    log_info "Restauration des fichiers depuis: ${FILES_BACKUP_FILE}"
    
    # Backup des fichiers actuels
    if [ -d "/config/www/uploads" ]; then
        log_info "Sauvegarde des fichiers actuels..."
        mv /config/www/uploads /config/www/uploads.before_restore_$(date +%Y%m%d_%H%M%S)
    fi
    
    # Extraction
    tar -xzf "${FILES_BACKUP_FILE}" -C /config/www/
    
    # Permissions
    chown -R ${PUID:-1000}:${PGID:-1000} /config/www/uploads
    chown -R ${PUID:-1000}:${PGID:-1000} /config/www/storage/uploads
    chown -R ${PUID:-1000}:${PGID:-1000} /config/www/public/uploads
    
    log_success "Fichiers restaurés"
}

# Fonction de restauration complète
restore_complete() {
    local BACKUP_FILE=$1
    
    log_warning "ATTENTION: Cette opération va écraser toutes les données actuelles!"
    read -p "Êtes-vous sûr de vouloir continuer? (yes/no): " confirm
    
    if [ "$confirm" != "yes" ]; then
        log_info "Restauration annulée"
        exit 0
    fi
    
    log_info "Restauration complète depuis: ${BACKUP_FILE}"
    
    # Déchiffrement si nécessaire
    if [[ "${BACKUP_FILE}" == *.enc ]]; then
        log_info "Déchiffrement du backup..."
        DECRYPTED_FILE="${BACKUP_FILE%.enc}"
        openssl enc -aes-256-cbc -d \
            -in "${BACKUP_FILE}" \
            -out "${DECRYPTED_FILE}" \
            -k "${BACKUP_ENCRYPTION_KEY}"
        BACKUP_FILE="${DECRYPTED_FILE}"
    fi
    
    # Extraction du backup complet
    TEMP_DIR="/tmp/restore_$(date +%Y%m%d_%H%M%S)"
    mkdir -p "${TEMP_DIR}"
    
    tar -xzf "${BACKUP_FILE}" -C "${TEMP_DIR}"
    
    # Restaurer la DB
    DB_FILE=$(find "${TEMP_DIR}" -name "*_db_*.sql.gz" | head -1)
    if [ -f "${DB_FILE}" ]; then
        restore_database "${DB_FILE}"
    fi
    
    # Restaurer les fichiers
    FILES_FILE=$(find "${TEMP_DIR}" -name "*_files_*.tar.gz" | head -1)
    if [ -f "${FILES_FILE}" ]; then
        restore_files "${FILES_FILE}"
    fi
    
    # Nettoyage
    rm -rf "${TEMP_DIR}"
    
    log_success "Restauration complète terminée"
    log_info "Redémarrez BookStack pour appliquer les changements"
}

# Menu interactif
interactive_menu() {
    echo -e "${GREEN}=== BookStack Restore Tool ===${NC}"
    echo ""
    echo "1) Lister les backups disponibles"
    echo "2) Restaurer un backup complet"
    echo "3) Restaurer uniquement la base de données"
    echo "4) Restaurer uniquement les fichiers"
    echo "5) Quitter"
    echo ""
    read -p "Choix [1-5]: " choice
    
    case $choice in
        1)
            list_backups
            echo ""
            read -p "Appuyez sur Entrée pour continuer..."
            interactive_menu
            ;;
        2)
            list_backups
            echo ""
            read -p "Entrez le chemin complet du backup complet: " backup_file
            if [ -f "${backup_file}" ]; then
                restore_complete "${backup_file}"
            else
                log_error "Fichier non trouvé: ${backup_file}"
            fi
            ;;
        3)
            list_backups
            echo ""
            read -p "Entrez le chemin complet du backup DB: " db_file
            if [ -f "${db_file}" ]; then
                restore_database "${db_file}"
            else
                log_error "Fichier non trouvé: ${db_file}"
            fi
            ;;
        4)
            list_backups
            echo ""
            read -p "Entrez le chemin complet du backup fichiers: " files_file
            if [ -f "${files_file}" ]; then
                restore_files "${files_file}"
            else
                log_error "Fichier non trouvé: ${files_file}"
            fi
            ;;
        5)
            echo "Au revoir!"
            exit 0
            ;;
        *)
            log_error "Choix invalide"
            interactive_menu
            ;;
    esac
}

# Point d'entrée principal
if [ $# -eq 0 ]; then
    interactive_menu
else
    case "$1" in
        list)
            list_backups
            ;;
        restore-db)
            if [ -z "$2" ]; then
                log_error "Usage: $0 restore-db <backup_file>"
                exit 1
            fi
            restore_database "$2"
            ;;
        restore-files)
            if [ -z "$2" ]; then
                log_error "Usage: $0 restore-files <backup_file>"
                exit 1
            fi
            restore_files "$2"
            ;;
        restore-complete)
            if [ -z "$2" ]; then
                log_error "Usage: $0 restore-complete <backup_file>"
                exit 1
            fi
            restore_complete "$2"
            ;;
        *)
            echo "Usage: $0 [list|restore-db|restore-files|restore-complete] [backup_file]"
            echo "   ou: $0 (pour le menu interactif)"
            exit 1
            ;;
    esac
fi
EOF

chmod +x "$TEMP_DIR/scripts/restore.sh"

# ========================================
# FICHIER 5: scripts/migrate.sh
# ========================================
cat > "$TEMP_DIR/scripts/migrate.sh" << 'EOF'
#!/bin/bash

# Script de migration depuis une installation BookStack existante
set -e

# Configuration
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${BLUE}[MIGRATE INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[MIGRATE SUCCESS]${NC} $1"; }
log_error() { echo -e "${RED}[MIGRATE ERROR]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[MIGRATE WARNING]${NC} $1"; }

# Vérifier les prérequis
check_requirements() {
    log_info "Vérification des prérequis..."
    
    # Vérifier les variables requises
    if [ -z "${MIGRATION_SOURCE_DB_HOST}" ]; then
        log_error "MIGRATION_SOURCE_DB_HOST non défini"
        exit 1
    fi
    
    if [ -z "${MIGRATION_SOURCE_PATH}" ] && [ -z "${MIGRATION_SOURCE_DB_NAME}" ]; then
        log_error "Aucune source de migration définie"
        exit 1
    fi
    
    log_success "Prérequis vérifiés"
}

# Migration de la base de données
migrate_database() {
    log_info "Migration de la base de données..."
    
    if [ -z "${MIGRATION_SOURCE_DB_HOST}" ]; then
        log_warning "Pas de base de données source définie, skip"
        return
    fi
    
    # Dump de la base source
    log_info "Export de la base de données source..."
    mysqldump \
        -h "${MIGRATION_SOURCE_DB_HOST}" \
        -u "${MIGRATION_SOURCE_DB_USER}" \
        -p"${MIGRATION_SOURCE_DB_PASS}" \
        --single-transaction \
        --routines \
        --triggers \
        --events \
        "${MIGRATION_SOURCE_DB_NAME}" > /tmp/migration_db.sql
    
    # Import dans la nouvelle base
    log_info "Import dans la nouvelle base de données..."
    mysql \
        -h bookstack_db \
        -u root \
        -p"${DB_ROOT_PASSWORD}" \
        "${DB_DATABASE}" < /tmp/migration_db.sql
    
    # Nettoyage
    rm /tmp/migration_db.sql
    
    log_success "Base de données migrée"
}

# Migration des fichiers
migrate_files() {
    log_info "Migration des fichiers..."
    
    if [ -z "${MIGRATION_SOURCE_PATH}" ]; then
        log_warning "Pas de chemin source défini, skip"
        return
    fi
    
    if [ ! -d "${MIGRATION_SOURCE_PATH}" ]; then
        log_error "Chemin source non trouvé: ${MIGRATION_SOURCE_PATH}"
        exit 1
    fi
    
    # Copie des uploads
    if [ -d "${MIGRATION_SOURCE_PATH}/uploads" ]; then
        log_info "Copie des uploads..."
        cp -r "${MIGRATION_SOURCE_PATH}/uploads" /config/www/
    fi
    
    # Copie du storage
    if [ -d "${MIGRATION_SOURCE_PATH}/storage/uploads" ]; then
        log_info "Copie du storage..."
        cp -r "${MIGRATION_SOURCE_PATH}/storage/uploads" /config/www/storage/
    fi
    
    # Copie des images publiques
    if [ -d "${MIGRATION_SOURCE_PATH}/public/uploads" ]; then
        log_info "Copie des images publiques..."
        cp -r "${MIGRATION_SOURCE_PATH}/public/uploads" /config/www/public/
    fi
    
    # Copie du .env si existe
    if [ -f "${MIGRATION_SOURCE_PATH}/.env" ]; then
        log_info "Copie de la configuration .env..."
        cp "${MIGRATION_SOURCE_PATH}/.env" /config/www/.env.migrated
        log_warning "Ancien .env sauvé dans .env.migrated - À vérifier manuellement"
    fi
    
    # Permissions
    chown -R ${PUID:-1000}:${PGID:-1000} /config/www/
    
    log_success "Fichiers migrés"
}

# Migration des thèmes personnalisés
migrate_themes() {
    log_info "Migration des thèmes personnalisés..."
    
    if [ -d "${MIGRATION_SOURCE_PATH}/themes" ]; then
        cp -r "${MIGRATION_SOURCE_PATH}/themes" /config/www/
        chown -R ${PUID:-1000}:${PGID:-1000} /config/www/themes
        log_success "Thèmes migrés"
    else
        log_info "Aucun thème personnalisé trouvé"
    fi
}

# Mise à jour de la configuration
update_configuration() {
    log_info "Mise à jour de la configuration..."
    
    # Mettre à jour l'APP_KEY si nécessaire
    if [ -f "/config/www/.env.migrated" ]; then
        OLD_APP_KEY=$(grep "APP_KEY=" /config/www/.env.migrated | cut -d'=' -f2)
        if [ ! -z "${OLD_APP_KEY}" ]; then
            log_info "Récupération de l'APP_KEY existante"
            sed -i "s/APP_KEY=.*/APP_KEY=${OLD_APP_KEY}/" /config/www/.env
        fi
    fi
    
    # Exécuter les migrations Laravel
    log_info "Exécution des migrations Laravel..."
    cd /config/www
    php artisan migrate --force
    
    # Clear cache
    php artisan cache:clear
    php artisan config:clear
    php artisan view:clear
    
    log_success "Configuration mise à jour"
}

# Vérification post-migration
verify_migration() {
    log_info "Vérification de la migration..."
    
    # Vérifier la connexion DB
    if mysql -h bookstack_db -u "${DB_USERNAME}" -p"${DB_PASSWORD}" "${DB_DATABASE}" -e "SELECT COUNT(*) FROM users;" > /dev/null 2>&1; then
        USER_COUNT=$(mysql -h bookstack_db -u "${DB_USERNAME}" -p"${DB_PASSWORD}" "${DB_DATABASE}" -e "SELECT COUNT(*) FROM users;" -s)
        log_success "Base de données OK - ${USER_COUNT} utilisateurs trouvés"
    else
        log_error "Impossible de se connecter à la base de données"
    fi
    
    # Vérifier les fichiers
    if [ -d "/config/www/uploads" ]; then
        FILE_COUNT=$(find /config/www/uploads -type f | wc -l)
        log_success "Fichiers OK - ${FILE_COUNT} fichiers trouvés"
    else
        log_warning "Aucun fichier upload trouvé"
    fi
    
    # Vérifier l'accès web
    if curl -f http://localhost/login > /dev/null 2>&1; then
        log_success "Interface web accessible"
    else
        log_warning "Interface web non accessible"
    fi
}

# Fonction principale
main() {
    echo -e "${GREEN}=== Migration BookStack ===${NC}"
    echo ""
    
    check_requirements
    
    # Créer un backup avant migration
    log_info "Création d'un backup de sécurité..."
    /scripts/backup.sh
    
    # Effectuer la migration
    migrate_database
    migrate_files
    migrate_themes
    update_configuration
    
    # Vérification
    verify_migration
    
    log_success "=== Migration terminée ===="
    log_info "Vérifiez que tout fonctionne correctement"
    log_info "Un backup a été créé dans /backups au cas où"
}

# Exécution
if [ "${MIGRATION_ENABLED}" = "true" ]; then
    main
else
    log_info "Migration non activée (MIGRATION_ENABLED != true)"
fi
EOF

chmod +x "$TEMP_DIR/scripts/migrate.sh"

# ========================================
# FICHIER 6: scripts/deploy.sh
# ========================================
cat > "$TEMP_DIR/scripts/deploy.sh" << 'EOF'
#!/bin/bash

set -e

# Variables
PROJECT_NAME="bookstack"
COMPOSE_FILE="docker-compose.yml"
ENV_FILE=".env"

# Couleurs
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $1"; }

# Afficher l'aide
show_help() {
    cat << EOF
${GREEN}BookStack Docker - Script de déploiement${NC}

${BLUE}Usage:${NC}
    ./deploy.sh [commande] [options]

${BLUE}Commandes:${NC}
    install         Installation initiale
    start           Démarrer les services
    stop            Arrêter les services
    restart         Redémarrer les services
    status          Statut des services
    logs [service]  Afficher les logs
    backup          Créer un backup
    restore         Restaurer un backup
    migrate         Migrer depuis une installation existante
    update          Mettre à jour BookStack
    shell [service] Accéder au shell d'un container
    clean           Nettoyer les données
    help            Afficher cette aide

${BLUE}Exemples:${NC}
    ./deploy.sh install
    ./deploy.sh logs bookstack
    ./deploy.sh backup
    ./deploy.sh shell bookstack
EOF
}

# Installation
install() {
    log_info "Installation de BookStack..."
    
    # Vérifier Docker
    if ! command -v docker &> /dev/null; then
        log_error "Docker n'est pas installé"
        exit 1
    fi
    
    # Créer le fichier .env
    if [ ! -f "$ENV_FILE" ]; then
        cp .env.example .env
        log_warning "Fichier .env créé - Éditez-le avec vos paramètres"
        
        # Générer une APP_KEY
        APP_KEY=$(openssl rand -base64 32)
        sed -i "s/APP_KEY=.*/APP_KEY=base64:${APP_KEY}/" .env
        log_info "APP_KEY générée automatiquement"
    fi
    
    # Créer les répertoires
    mkdir -p data/{uploads,storage,themes,public} backups/{db,files,complete} migrations
    
    # Démarrer les services
    docker-compose up -d
    
    # Attendre que les services soient prêts
    log_info "Attente du démarrage des services..."
    sleep 15
    
    # Initialiser la base de données
    docker-compose exec bookstack php artisan migrate --force
    
    log_success "Installation terminée!"
    log_info "URL: http://localhost:8080"
    log_info "Email: admin@admin.com"
    log_info "Password: password"
    log_warning "CHANGEZ LE MOT DE PASSE IMMÉDIATEMENT!"
}

# Démarrage
start() {
    log_info "Démarrage de BookStack..."
    docker-compose up -d
    log_success "Services démarrés"
}

# Arrêt
stop() {
    log_info "Arrêt de BookStack..."
    docker-compose down
    log_success "Services arrêtés"
}

# Redémarrage
restart() {
    log_info "Redémarrage de BookStack..."
    docker-compose restart
    log_success "Services redémarrés"
}

# Statut
status() {
    docker-compose ps
}

# Logs
logs() {
    service=${1:-}
    if [ -z "$service" ]; then
        docker-compose logs -f --tail=100
    else
        docker-compose logs -f --tail=100 $service
    fi
}

# Backup
backup() {
    log_info "Création d'un backup..."
    docker-compose exec bookstack /scripts/backup.sh
    log_success "Backup créé dans ./backups/"
}

# Restore
restore() {
    log_info "Restauration..."
    docker-compose exec bookstack /scripts/restore.sh
}

# Migration
migrate() {
    log_info "Migration depuis une installation existante..."
    
    # Activer la migration dans .env
    sed -i 's/MIGRATION_ENABLED=.*/MIGRATION_ENABLED=true/' .env
    
    # Demander les informations
    read -p "Chemin vers l'installation BookStack existante: " source_path
    read -p "Host de la base de données source: " db_host
    read -p "Nom de la base de données source: " db_name
    read -p "Utilisateur de la base de données source: " db_user
    read -sp "Mot de passe de la base de données source: " db_pass
    echo ""
    
    # Mettre à jour .env
    cat >> .env << EOF

# Migration
MIGRATION_SOURCE_PATH=${source_path}
MIGRATION_SOURCE_DB_HOST=${db_host}
MIGRATION_SOURCE_DB_NAME=${db_name}
MIGRATION_SOURCE_DB_USER=${db_user}
MIGRATION_SOURCE_DB_PASS=${db_pass}
EOF
    
    # Lancer la migration
    docker-compose exec bookstack /scripts/migrate.sh
    
    # Désactiver la migration
    sed -i 's/MIGRATION_ENABLED=.*/MIGRATION_ENABLED=false/' .env
    
    log_success "Migration terminée"
}

# Update
update() {
    log_info "Mise à jour de BookStack..."
    
    # Backup avant update
    backup
    
    # Pull nouvelle image
    docker-compose pull bookstack
    
    # Recréer le container
    docker-compose up -d bookstack
    
    # Migrations DB
    docker-compose exec bookstack php artisan migrate --force
    
    # Clear cache
    docker-compose exec bookstack php artisan cache:clear
    docker-compose exec bookstack php artisan config:clear
    docker-compose exec bookstack php artisan view:clear
    
    log_success "Mise à jour terminée"
}

# Shell
shell() {
    service=${1:-bookstack}
    docker-compose exec $service /bin/bash
}

# Clean
clean() {
    log_warning "Cette opération va supprimer toutes les données!"
    read -p "Êtes-vous sûr? (yes/no): " confirm
    
    if [ "$confirm" = "yes" ]; then
        docker-compose down -v
        rm -rf data/* backups/* migrations/*
        log_success "Nettoyage terminé"
    else
        log_info "Annulé"
    fi
}

# Main
case "${1:-help}" in
    install) install ;;
    start) start ;;
    stop) stop ;;
    restart) restart ;;
    status) status ;;
    logs) logs $2 ;;
    backup) backup ;;
    restore) restore ;;
    migrate) migrate ;;
    update) update ;;
    shell) shell $2 ;;
    clean) clean ;;
    help|*) show_help ;;
esac
EOF

chmod +x "$TEMP_DIR/scripts/deploy.sh"

# ========================================
# FICHIER 7: README.md
# ========================================
cat > "$TEMP_DIR/README.md" << 'EOF'
# 📚 BookStack Docker - Configuration Complète

Stack Docker complète pour BookStack avec support OIDC, LDAP, SAML2, Redis, backups automatiques et migration.

## ✨ Fonctionnalités

- 📖 **BookStack** avec toutes les fonctionnalités
- 🗄️ **MariaDB** optimisée pour BookStack
- 🚀 **Redis** pour cache et sessions
- 🔐 **OIDC/LDAP/SAML2** pour authentification SSO
- 💾 **Backups automatiques** avec rotation
- 🔄 **Migration** depuis installation existante
- 📊 **Monitoring** avec Prometheus (optionnel)
- 🎨 **Draw.io & PlantUML** intégrés (optionnel)
- 🔧 **+100 variables** de configuration

## 🚀 Installation Rapide

```bash
# 1. Configuration
cp .env.example .env
nano .env  # Éditer au minimum : DB_PASSWORD, APP_URL

# 2. Installation
./scripts/deploy.sh install

# 3. Accès
# http://localhost:8080
# Email: admin@admin.com
# Password: password (À CHANGER!)
```

## 📁 Structure

```
bookstack-docker/
├── docker-compose.yml     # Stack Docker
├── .env                  # Configuration (100+ variables)
├── scripts/
│   ├── deploy.sh        # Script de gestion principal
│   ├── backup.sh        # Sauvegarde automatique
│   ├── restore.sh       # Restauration
│   └── migrate.sh       # Migration depuis existant
├── data/                # Données BookStack
│   ├── uploads/         # Fichiers uploadés
│   ├── storage/         # Storage Laravel
│   └── themes/          # Thèmes personnalisés
├── backups/             # Sauvegardes
│   ├── db/             # Backups base de données
│   ├── files/          # Backups fichiers
│   └── complete/       # Backups complets
└── migrations/          # Fichiers de migration
```

## 🔧 Configuration

### Variables Principales

| Variable | Description | Défaut |
|----------|-------------|--------|
| `BOOKSTACK_VERSION` | Version BookStack | `latest` |
| `APP_URL` | URL publique | `http://localhost:8080` |
| `APP_KEY` | Clé de chiffrement (32 car.) | Auto-générée |
| `DB_PASSWORD` | Mot de passe MySQL | À définir |
| `AUTH_METHOD` | Méthode auth | `standard` |

### Configuration OIDC (Keycloak, Azure AD, etc.)

```bash
# Dans .env
AUTH_METHOD=oidc
OIDC_NAME=SSO
OIDC_CLIENT_ID=bookstack
OIDC_CLIENT_SECRET=your-secret
OIDC_ISSUER=https://auth.example.com/realms/main
OIDC_ISSUER_DISCOVER=true
OIDC_USER_TO_GROUPS=true
OIDC_GROUPS_CLAIM=groups
```

### Configuration LDAP

```bash
AUTH_METHOD=ldap
LDAP_SERVER=ldap://ldap.example.com:389
LDAP_BASE_DN=dc=example,dc=com
LDAP_DN=cn=admin,dc=example,dc=com
LDAP_PASS=admin_password
LDAP_USER_FILTER=(&(uid={user}))
LDAP_EMAIL_ATTRIBUTE=mail
```

### Optimisations MySQL

```bash
# Performance pour production
DB_BUFFER_POOL_SIZE=1G      # 70% de la RAM disponible
DB_MAX_CONNECTIONS=500       # Selon charge
DB_LOG_FILE_SIZE=128M        # Logs InnoDB
DB_QUERY_CACHE_SIZE=32M      # Cache requêtes
```

### Redis pour Performance

```bash
# Cache et sessions dans Redis
CACHE_DRIVER=redis
SESSION_DRIVER=redis
REDIS_MAXMEMORY=256mb
QUEUE_CONNECTION=redis
```

## 💾 Sauvegarde et Restauration

### Backup Automatique

```bash
# Configuration dans .env
BACKUP_SCHEDULE=0 2 * * *    # Tous les jours à 2h
BACKUP_RETENTION_DAYS=30      # Garder 30 jours
BACKUP_ENCRYPTION=true        # Chiffrer les backups

# Backup manuel
./scripts/deploy.sh backup
```

### Restauration

```bash
# Menu interactif
./scripts/deploy.sh restore

# Ou directement
docker exec bookstack-app /scripts/restore.sh restore-complete /backups/complete/bookstack_backup_20240115.tar.gz
```

## 🔄 Migration depuis Existant

```bash
# 1. Configurer dans .env
MIGRATION_ENABLED=true
MIGRATION_SOURCE_PATH=/path/to/old/bookstack
MIGRATION_SOURCE_DB_HOST=old-mysql-host
MIGRATION_SOURCE_DB_NAME=old_bookstack_db
MIGRATION_SOURCE_DB_USER=old_user
MIGRATION_SOURCE_DB_PASS=old_password

# 2. Lancer la migration
./scripts/deploy.sh migrate
```

## 📊 Monitoring (Optionnel)

```bash
# Activer Prometheus et MySQL Exporter
docker-compose --profile monitoring up -d

# Accès
# Prometheus: http://localhost:9090
# Métriques MySQL: http://localhost:9104/metrics
```

## 🎨 Intégrations

### Draw.io

```bash
# Activer Draw.io
docker-compose --profile drawio up -d

# Dans .env
DRAWIO_HOST=http://localhost:8081
```

### PlantUML

```bash
# Activer PlantUML
docker-compose --profile plantuml up -d

# Dans .env
PLANTUML_URL=http://localhost:8082
```

## 🔍 Commandes Utiles

```bash
# Statut
./scripts/deploy.sh status

# Logs
./scripts/deploy.sh logs bookstack
./scripts/deploy.sh logs bookstack_db

# Shell dans container
./scripts/deploy.sh shell bookstack
./scripts/deploy.sh shell bookstack_db

# Mise à jour BookStack
./scripts/deploy.sh update

# Nettoyage complet
./scripts/deploy.sh clean
```

## 🚨 Sécurité

### Checklist Production

- [ ] Changer le mot de passe admin par défaut
- [ ] Définir des mots de passe forts dans .env
- [ ] Configurer HTTPS (reverse proxy)
- [ ] Activer `SESSION_SECURE_COOKIE=true` si HTTPS
- [ ] Limiter les accès réseau Docker
- [ ] Activer les backups automatiques chiffrés
- [ ] Configurer fail2ban pour BookStack
- [ ] Désactiver `APP_DEBUG=false`
- [ ] Configurer `ALLOWED_IFRAME_HOSTS`

### Permissions Fichiers

```bash
# Fixer les permissions
chown -R 1000:1000 data/
chmod -R 755 data/
chmod -R 700 backups/
```

## 🐛 Dépannage

### Erreur de permission

```bash
# Ajuster PUID/PGID dans .env
PUID=$(id -u)
PGID=$(id -g)
```

### Base de données inaccessible

```bash
# Vérifier la santé
docker-compose ps
docker-compose logs bookstack_db

# Recréer si nécessaire
docker-compose down
docker-compose up -d bookstack_db
# Attendre 30 secondes
docker-compose up -d bookstack
```

### Cache corrompu

```bash
docker exec bookstack-app php artisan cache:clear
docker exec bookstack-app php artisan config:clear
docker exec bookstack-app php artisan view:clear
```

### Migration échouée

```bash
docker exec bookstack-app php artisan migrate:rollback
docker exec bookstack-app php artisan migrate --force
```

## 📚 Documentation

- [BookStack Documentation](https://www.bookstackapp.com/docs/)
- [BookStack API](https://demo.bookstackapp.com/api/docs)
- [Configuration OIDC](https://www.bookstackapp.com/docs/admin/oidc-auth/)
- [Configuration LDAP](https://www.bookstackapp.com/docs/admin/ldap-auth/)

## 📄 Licence

MIT License - Même licence que BookStack
EOF

# ========================================
# FICHIER 8: config/prometheus.yml
# ========================================
cat > "$TEMP_DIR/config/prometheus.yml" << 'EOF'
global:
  scrape_interval: 15s
  evaluation_interval: 15s

scrape_configs:
  - job_name: 'mysql'
    static_configs:
      - targets: ['mysql_exporter:9104']
        labels:
          service: 'bookstack-db'
  
  - job_name: 'redis'
    static_configs:
      - targets: ['redis:6379']
        labels:
          service: 'bookstack-redis'
EOF

# ========================================
# FICHIER 9: .gitignore
# ========================================
cat > "$TEMP_DIR/.gitignore" << 'EOF'
.env
data/
backups/
migrations/
*.sql
*.tar.gz
*.log
.env.backup
.env.migrated
EOF

# ========================================
# FICHIER 10: CONFIGURATION_OIDC.md
# ========================================
cat > "$TEMP_DIR/CONFIGURATION_OIDC.md" << 'EOF'
# Configuration OIDC pour BookStack

## Keycloak

### 1. Créer le client

1. Clients → Create
2. Client ID: `bookstack`
3. Client Protocol: `openid-connect`
4. Root URL: `https://bookstack.example.com`

### 2. Configuration du client

- Access Type: `confidential`
- Valid Redirect URIs: `https://bookstack.example.com/*`
- Base URL: `/`
- Web Origins: `+`

### 3. Mappers nécessaires

Créer ces mappers dans l'onglet Mappers:

#### Email
- Name: `email`
- Mapper Type: `User Property`
- Property: `email`
- Token Claim Name: `email`

#### Name
- Name: `name`
- Mapper Type: `User's full name`
- Token Claim Name: `name`

#### Groups
- Name: `groups`
- Mapper Type: `Group Membership`
- Token Claim Name: `groups`
- Full group path: OFF

### 4. Configuration BookStack (.env)

```bash
AUTH_METHOD=oidc
OIDC_NAME=Keycloak
OIDC_CLIENT_ID=bookstack
OIDC_CLIENT_SECRET=<client-secret-from-keycloak>
OIDC_ISSUER=https://keycloak.example.com/realms/main
OIDC_ISSUER_DISCOVER=true
OIDC_USER_TO_GROUPS=true
OIDC_GROUPS_CLAIM=groups
OIDC_REMOVE_FROM_GROUPS=true
```

## Azure AD

### Configuration BookStack (.env)

```bash
AUTH_METHOD=oidc
OIDC_NAME=Azure
OIDC_CLIENT_ID=<application-id>
OIDC_CLIENT_SECRET=<client-secret>
OIDC_ISSUER=https://login.microsoftonline.com/<tenant-id>/v2.0
OIDC_ISSUER_DISCOVER=true
OIDC_USER_TO_GROUPS=true
OIDC_GROUPS_CLAIM=groups
OIDC_DUMP_USER_DETAILS=true  # Pour debug
```

## Google Workspace

```bash
AUTH_METHOD=oidc
OIDC_NAME=Google
OIDC_CLIENT_ID=<client-id>.apps.googleusercontent.com
OIDC_CLIENT_SECRET=<client-secret>
OIDC_ISSUER=https://accounts.google.com
OIDC_ISSUER_DISCOVER=true
```

## Mapping des Groupes

BookStack peut synchroniser automatiquement les groupes OIDC:

1. Créer les rôles dans BookStack avec les MÊMES noms que les groupes OIDC
2. Activer `OIDC_USER_TO_GROUPS=true`
3. Les utilisateurs seront automatiquement assignés aux rôles correspondants

## Debug

Si la connexion ne fonctionne pas:

```bash
# Activer le debug
OIDC_DUMP_USER_DETAILS=true
APP_DEBUG=true
LOG_LEVEL=debug

# Vérifier les logs
docker-compose logs -f bookstack
```

## Déconnexion SSO

Pour activer la déconnexion SSO:

```bash
OIDC_END_SESSION_ENDPOINT=https://keycloak.example.com/realms/main/protocol/openid-connect/logout
```
EOF

# ========================================
# Créer l'archive
# ========================================
cd /tmp
tar -czf "$ARCHIVE_NAME" -C /tmp bookstack-docker

# Calculer la taille
SIZE=$(du -h "$ARCHIVE_NAME" | cut -f1)

# Message de succès
echo ""
echo -e "${GREEN}✅ Archive BookStack créée avec succès !${NC}"
echo ""
echo "📦 Fichier : $ARCHIVE_NAME"
echo "📏 Taille : $SIZE"
echo "📁 Contenu : Configuration complète BookStack"
echo ""
echo -e "${BLUE}Pour extraire et démarrer :${NC}"
echo "tar -xzf $ARCHIVE_NAME"
echo "cd bookstack-docker"
echo "cp .env.example .env"
echo "nano .env  # Configurer au minimum: DB_PASSWORD, APP_URL"
echo "./scripts/deploy.sh install"
echo ""
echo -e "${GREEN}Fonctionnalités incluses :${NC}"
echo "✅ BookStack avec version configurable"
echo "✅ Support OIDC/LDAP/SAML2 complet"
echo "✅ Redis pour cache et sessions"
echo "✅ Backups automatiques avec chiffrement"
echo "✅ Migration depuis installation existante"
echo "✅ +100 variables d'optimisation"
echo "✅ Scripts de gestion complets"
echo "✅ Monitoring avec Prometheus"
echo "✅ Draw.io et PlantUML intégrés"
echo ""
echo -e "${YELLOW}Accès après installation :${NC}"
echo "URL: http://localhost:8080"
echo "Email: admin@admin.com"
echo "Password: password (À CHANGER!)"

# Déplacer l'archive si possible
if [ -w "$(pwd)" ]; then
    mv "/tmp/$ARCHIVE_NAME" "./"
    echo ""
    echo -e "${GREEN}📍 Archive disponible : $(pwd)/$ARCHIVE_NAME${NC}"
fi