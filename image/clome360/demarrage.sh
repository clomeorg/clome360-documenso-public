#!/bin/sh
# Démarrage de Clome360 Sign, à la place du start.sh officiel (dont il reprend
# les migrations et le lancement du serveur).
#
# Variables lues en plus de celles de Documenso :
#   SIGNING_KEY_PEM, SIGNING_CERT_PEM, SIGNING_PASSPHRASE — le certificat de
#     scellement (clome360-infisical, /documenso) ;
#   SYNC_EMAIL, SYNC_PASSWORD — le compte technique admin (configurer.mjs).
set -eu

cd /app/apps/remix

# 1. Le certificat de scellement, en PKCS#12 : Documenso ne lit que ce format.
#    Assemblé dans /tmp (le système de fichiers du conteneur), jamais écrit
#    ailleurs. Sans les PEM, Documenso démarre quand même mais ne scelle rien :
#    on refuse de démarrer plutôt que de servir des signatures impossibles.
if [ -z "${SIGNING_KEY_PEM:-}" ] || [ -z "${SIGNING_CERT_PEM:-}" ] || [ -z "${SIGNING_PASSPHRASE:-}" ]; then
    echo "clome360 : SIGNING_KEY_PEM, SIGNING_CERT_PEM et SIGNING_PASSPHRASE sont requis." >&2
    exit 1
fi
umask 077
printf '%s\n' "$SIGNING_KEY_PEM" > /tmp/signature.key
printf '%s\n' "$SIGNING_CERT_PEM" > /tmp/signature.crt
openssl pkcs12 -export -inkey /tmp/signature.key -in /tmp/signature.crt \
    -name "Clome360 Sign" -out /tmp/signature.p12 -passout env:SIGNING_PASSPHRASE
rm -f /tmp/signature.key /tmp/signature.crt
export NEXT_PRIVATE_SIGNING_TRANSPORT=local
export NEXT_PRIVATE_SIGNING_LOCAL_FILE_PATH=/tmp/signature.p12
export NEXT_PRIVATE_SIGNING_PASSPHRASE="$SIGNING_PASSPHRASE"
unset SIGNING_KEY_PEM

# 2. Les migrations, comme le start.sh officiel.
export NEXT_PRIVATE_DIRECT_DATABASE_URL="${NEXT_PRIVATE_DIRECT_DATABASE_URL:-$NEXT_PRIVATE_DATABASE_URL}"
npx prisma migrate deploy --schema ../../packages/prisma/schema.prisma

# 3. Ce que Clome360 Sign exige en base. Idempotent : rejoué à chaque démarrage.
node clome360/configurer.mjs

# 4. Le serveur.
HOSTNAME=0.0.0.0 exec node build/server/main.js
