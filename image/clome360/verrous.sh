#!/bin/sh
# Les verrous de Clome360 Sign, posés au BUILD de l'image sur le serveur de
# Documenso (build/server/hono, chargé tel quel par main.js) et sur son
# interface (build/client, build/server/assets).
#
# 1. Webhooks et jetons d'API.
#
# Créer un webhook ou un jeton d'API exige, chez Documenso, de « gérer
# l'équipe » (MANAGE_TEAM : ADMIN et MANAGER d'équipe). Aucun compte client
# n'est plus MANAGER (décision du 31 octobre 2026), mais un rôle posé à la main
# suffirait, et le pod n'a pas de
# filtrage en sortie : un webhook ferait appeler par le cluster n'importe
# quelle adresse, internes comprises. Ces trois créations passent donc à
# DELETE_TEAM (ADMIN d'équipe seulement) : en pratique le seul compte technique,
# propriétaire des organisations clientes. Les ouvrir aux clients sera une
# option, avec un filtrage en sortie.
#
# 2. Organisations, équipes, invitations.
#
# Sans facturation Stripe, Documenso laisse TOUT compte créer des organisations
# à volonté, et y créer des équipes et inviter qui il veut (sa Personal
# Organisation comprise, dont il est propriétaire). Rien ne s'y envoie (quota
# nul hors organisations clientes, configurer.mjs), mais les invitations, elles,
# partent par e-mail de no-reply@clome360.ch vers n'importe quelle adresse, et
# l'instance partagée se remplit d'organisations sans client. Sur une instance
# mutualisée, c'est le portail qui crée tout, par le compte technique : ces
# routes sont réservées aux administrateurs de l'instance (rôle ADMIN de
# Documenso), soit `sync@`. Les routes d'administration (admin.*) le sont déjà.
# Quitter l'organisation aussi : l'appartenance suit le portail. Et supprimer
# son propre compte : il transférerait ses documents et ne retirerait pas ses
# accès, qui se gèrent dans le portail.
#
# Clés d'accès aussi (voir 5).
#
# 3. Pas d'organisation personnelle.
#
# Documenso en donne une à chaque compte, qui en est propriétaire : écrans de
# gestion, équipe propre, tout cela sans pouvoir rien envoyer (quota nul). Un
# compte né par la connexion Zitadel n'en reçoit plus : il n'a que l'organisation
# de son client, où le portail l'invite.
#
# 5. Pas de sécurité de compte dans Sign.
#
# C'est Zitadel qui porte le mot de passe et la double authentification. Dans
# Documenso, ces réglages ne protègent pas la connexion SSO et n'ont pas de
# sens : page « Sécurité » redirigée vers le profil, routes refusées à tous
# (mot de passe, 2FA, comptes liés) dans le serveur lui-même, sans dépendre du
# WAF. Reste ouverte la connexion par mot de passe (authorize), dont le compte
# technique a besoin et que le WAF ferme au public. La lecture des clés d'accès
# reste : la signature d'un document peut la consulter.
#
# 6. Pas d'assistance Documenso.
#
# Les clients passent par le support de Clome360 : l'entrée « Assistance » du
# menu est masquée et sa page (/o/<org>/support) renvoie à l'accueil.
#
# 7. Nom et photo viennent de Zitadel.
#
# Repris à chaque connexion OIDC (identite.js). Dans le profil, le nom est en
# lecture seule et la carte de la photo retirée ; au serveur, le nom envoyé est
# ignoré et changer une photo réservé au compte technique. La signature
# enregistrée reste modifiable.
#
# 8. Les documents sont confidentiels, y compris entre collègues.
#
# Visibilité ADMIN par défaut (configurer.mjs la pose aussi sur l'existant) : un
# membre ne voit que ses documents et ceux qu'il doit signer. Documenso laisse
# pourtant passer, essais du 1er novembre 2026 à l'appui (essais/scripts/
# confidentialite.py) : le PDF par son adresse directe (l'accès au fichier ne
# regarde que l'appartenance à l'équipe), les adresses des signataires d'autrui
# (suggestions de destinataires), et un auteur peut élargir la visibilité des
# siens. Corrigés ici, avec les statistiques d'équipe et d'organisation, et le
# passage d'un modèle en modèle d'organisation.
#
# Et entre clients (faille de Documenso, essai du 1er novembre 2026) : tout compte
# connecté obtenait les noms et e-mails des membres de n'importe quelle équipe par
# les suggestions de destinataires, en lui passant son identifiant.
#
# 9. Pas de lien public de modèle.
#
# Un lien direct laisse n'importe qui, sans invitation, créer et signer un
# document dans l'organisation du client. Décision du 1er novembre 2026 : retiré.
# Routes refusées à tous, adresses /d/ en 404, dialogue vidé dans l'interface.
#
# 4. L'interface suit.
#
# Les verrous 2 et 3 tiennent au serveur ; ces entrées ne mèneraient plus qu'à
# un refus. « Créer une organisation », « Créer une équipe », « Quitter »,
# « Supprimer le compte », « Sécurité » : masquées.
#
# Monter Documenso : si un motif n'est plus trouvé, le build échoue — relire
# le fichier, ne pas retirer le contrôle.
set -eu

H=/app/apps/remix/build/server/hono/packages/lib/server-only
AVANT="TEAM_MEMBER_ROLE_PERMISSIONS_MAP\['MANAGE_TEAM'\]"
APRES="TEAM_MEMBER_ROLE_PERMISSIONS_MAP['DELETE_TEAM']"

for f in webhooks/create-webhook.js public-api/create-api-token.js webhooks/zapier/subscribe.js; do
  if ! grep -q "$AVANT" "$H/$f"; then
    echo "clome360 : verrou introuvable dans $f (Documenso a changé ?)" >&2
    exit 1
  fi
  sed -i "s/$AVANT/$APRES/g" "$H/$f"
  grep -q "$AVANT" "$H/$f" && { echo "clome360 : verrou non posé dans $f" >&2; exit 1; }
  echo "clome360 : verrou posé — $f"
done

T=/app/apps/remix/build/server/hono/packages/trpc/server
ERREUR="import { AppError as Clome360AppError } from '../../../lib/errors/app-error.js';"
GARDE="if (!ctx.user.roles.includes('ADMIN')) throw new Clome360AppError('UNAUTHORIZED', { message: 'Réservé à Clome360 : passe par le portail app.clome360.ch.' });"

for f in organisation-router/create-organisation.js organisation-router/create-organisation-member-invites.js \
  organisation-router/resend-organisation-member-invite.js organisation-router/leave-organisation.js \
  team-router/create-team.js auth-router/create-passkey.js auth-router/create-passkey-registration-options.js \
  team-router/get-team-analytics-overview.js team-router/get-team-analytics-documents-over-time.js \
  team-router/get-team-analytics-status-breakdown.js team-router/get-team-analytics-template-usage.js \
  team-router/get-team-analytics-member-activity.js organisation-router/get-organisation-analytics-overview.js \
  organisation-router/get-organisation-analytics-documents-over-time.js organisation-router/get-organisation-analytics-status-breakdown.js \
  organisation-router/get-organisation-analytics-team-activity.js organisation-router/get-organisation-analytics-template-usage.js; do
  # Le début du gestionnaire : « .mutation(async ({ ... }) => { » ou .query, sur
  # plusieurs lignes ; la garde se pose juste derrière (node : l'image n'a ni
  # perl ni python).
  GARDE="$GARDE" node -e '
    const fs = require("fs"), f = process.argv[1], s = fs.readFileSync(f, "utf8")
    const t = s.replace(/(\.(?:mutation|query)\(async \(\{[^)]*?\}\) => \{)/, (m) => `${m}\n  ${process.env.GARDE}`)
    if (t === s) process.exit(1)
    fs.writeFileSync(f, t)
  ' "$T/$f" || {
    echo "clome360 : verrou introuvable dans $f (Documenso a changé ?)" >&2
    exit 1
  }
  sed -i "1i $ERREUR" "$T/$f"
  [ "$(grep -c "Clome360AppError('UNAUTHORIZED'" "$T/$f")" = 1 ] || { echo "clome360 : verrou non posé dans $f" >&2; exit 1; }
  echo "clome360 : verrou posé — $f"
done

# Supprimer son compte : la route est dans le routeur du profil, parmi d'autres.
GARDE="$GARDE" node -e '
  const fs = require("fs"), f = process.argv[1], s = fs.readFileSync(f, "utf8")
  const t = s.replace(/(deleteAccount:\s*authenticatedProcedure\.mutation\(async \(\{[^)]*?\}\) => \{)/, (m) => `${m}\n    ${process.env.GARDE}`)
  if (t === s) process.exit(1)
  fs.writeFileSync(f, t)
' "$T/profile-router/router.js" || { echo "clome360 : verrou introuvable dans profile-router/router.js (Documenso a changé ?)" >&2; exit 1; }
GARDE="$GARDE" node -e '
  const fs = require("fs"), f = process.argv[1], s = fs.readFileSync(f, "utf8")
  const garde = s.replace(/(setProfileImage:\s*authenticatedProcedure\.input\([^)]*\)\.mutation\(async \(\{[^)]*?\}\) => \{)/, (m) => `${m}\n    ${process.env.GARDE}`)
  const nom = garde.replace(/(updateProfile\(\{\s*userId: ctx\.user\.id,\s*)name,/, "$1name: ctx.user.name,")
  if (garde === s || nom === garde) process.exit(1)
  fs.writeFileSync(f, nom)
' "$T/profile-router/router.js" || { echo "clome360 : photo ou nom introuvable dans profile-router/router.js (Documenso a changé ?)" >&2; exit 1; }
sed -i "1i $ERREUR" "$T/profile-router/router.js"
echo "clome360 : verrou posé — profile-router/router.js"

# 3. Le compte né par OIDC : sans organisation personnelle.
F=/app/apps/remix/build/server/hono/packages/auth/server/lib/utils/handle-oauth-callback-url.js
grep -q 'onCreateUserHook(createdUser)' "$F" || { echo "clome360 : verrou introuvable dans handle-oauth-callback-url.js (Documenso a changé ?)" >&2; exit 1; }
sed -i 's/onCreateUserHook(createdUser)/onCreateUserHook(createdUser, { skipPersonalOrganisation: true })/' "$F"

# 7. Nom et photo repris à chaque connexion : aux trois sorties du rappel.
cp /app/apps/remix/clome360/identite.js "$(dirname "$F")/clome360-identite.js"
node -e '
  const fs = require("fs"), f = process.argv[1]; let s = fs.readFileSync(f, "utf8")
  const avant = s
  s = s.replace(/const \{\s*email,\s*name,\s*sub,/, (m) => m.replace("name,", "name,\n    picture,"))
  s = s.replace(/return \{\s*email,\s*name,\s*sub,/, (m) => "const picture = typeof claims.picture === \"string\" ? claims.picture : null;\n  " + m.replace("name,", "name,\n    picture,"))
  let n = 0
  s = s.replace(/await onAuthorize\(\{\s*userId: (existingAccount\.user\.id|userWithSameEmail\.id|createdUser\.id)/g, (m, id) => { n++; return `await synchroniserIdentite({ userId: ${id}, name, picture });\n  ${m}` })
  if (n !== 3 || !s.includes("name,\n    picture,") || s === avant) process.exit(1)
  fs.writeFileSync(f, `import { synchroniserIdentite } from "./clome360-identite.js";\n${s}`)
' "$F" || { echo "clome360 : rappel OIDC introuvable (Documenso a changé ?)" >&2; exit 1; }
echo "clome360 : verrou posé — identité reprise de Zitadel"
echo "clome360 : verrou posé — handle-oauth-callback-url.js"

# 8. Les documents confidentiels. Chaque motif doit être trouvé, sinon le build échoue.
node -e '
  const fs = require("fs")
  const H = "/app/apps/remix/build/server/hono"
  const P = `${H}/packages/lib`
  const corrections = [
    // Le fichier : la même règle que le document (auteur, ou visibilité permise par le rôle).
    [`${H}/server/api/files/files.js`, /(teamId: envelope\.teamId,\s*)(envelopeType: envelope\.type,)/g, "$1envelopeId: envelope.id,\n    $2", 2],
    [`${H}/server/api/files/files.helpers.js`, /(const checkEnvelopeFileAccess = async \(\{\s*userId,)/, "$1\n  envelopeId,", 1],
    [`${H}/server/api/files/files.helpers.js`, /if \(team\) \{\s*return true;\s*\}/, "if (team) {\n    return (await prismaWithReplicas.envelope.count({ where: { id: envelopeId, OR: [{ userId }, { visibility: { in: TEAM_DOCUMENT_VISIBILITY_MAP[team.currentTeamRole] } }] } })) > 0;\n  }", 1],
    [`${H}/server/api/files/files.helpers.js`, /^/, "import { TEAM_DOCUMENT_VISIBILITY_MAP } from \"../../../packages/lib/constants/teams.js\";\n", 1],
    // Les suggestions : seulement les signataires de ses propres documents.
    [`${P}/server-only/recipient/get-recipient-suggestions.js`, /(type: EnvelopeType\.DOCUMENT,\s*)(team: buildTeamWhereQuery)/, "$1userId,\n        $2", 1],
    // Entre clients : Documenso cherche les membres de l’équipe demandée sans vérifier que le
    // compte en est : un entête x-team-id livrait les noms et e-mails de n’importe quelle équipe.
    [`${P}/server-only/recipient/get-recipient-suggestions.js`, /if \(teamId\) \{/, "if (teamId && (await prismaWithReplicas.team.count({ where: buildTeamWhereQuery({ teamId, userId }) })) > 0) {", 1],
    // La visibilité : ni choisie à la création, ni changée, sauf par un administrateur d’équipe.
    [`${P}/server-only/envelope/create-envelope.js`, /const visibility = visibilityOverride \|\| settings\.documentVisibility;/, "const visibility = settings.documentVisibility;", 1],
    [`${P}/server-only/envelope/update-envelope.js`, /if \(!isEnvelopeOwner && data\?\.visibility && !canAccessTeamDocument\(team\.currentTeamRole, data\.visibility\)\)/, "if (team.currentTeamRole !== \"ADMIN\" && ((data?.visibility && data.visibility !== envelope.visibility) || (data?.templateType && data.templateType !== envelope.templateType)))", 1],
    // Un dossier non plus : sa visibilité reste celle posée à sa création.
    [`${P}/server-only/folder/update-folder.js`, /name,\s*visibility,\s*pinned\s*\} = data;/, "name,\n    pinned\n  } = data;\n  const visibility = undefined;", 1],
    // Un dossier en visibilité ADMIN reste à son auteur : Documenso ne regarde que le rôle, et
    // un membre ne pourrait plus ni renommer, ni supprimer, ni remplir ses propres dossiers.
    ...[
      [`${P}/server-only/folder/find-folders.js`, "userId"],
      [`${P}/server-only/folder/get-folder-by-id.js`, "userId"],
      [`${P}/server-only/folder/update-folder.js`, "userId"],
      [`${P}/server-only/folder/delete-folder.js`, "userId"],
      [`${P}/server-only/envelope/update-envelope.js`, "userId"],
      [`${H}/packages/trpc/server/envelope-router/bulk-move-envelopes.js`, "user.id"],
    ].map(([f, qui]) => [f, /visibility:\s*\{\s*in: TEAM_DOCUMENT_VISIBILITY_MAP\[team\.currentTeamRole\]\s*\}/, `OR: [{ userId: ${qui} }, { visibility: { in: TEAM_DOCUMENT_VISIBILITY_MAP[team.currentTeamRole] } }]`, 1]),
    [`${P}/server-only/folder/delete-folder.js`, /const hasPermission = canAccessTeamDocument\(team\.currentTeamRole, folder\.visibility\);/, "const hasPermission = folder.userId === userId || canAccessTeamDocument(team.currentTeamRole, folder.visibility);", 1],
    // Le défaut des organisations créées désormais.
    [`${P}/utils/organisations.js`, /documentVisibility: DocumentVisibility\.EVERYONE/, "documentVisibility: DocumentVisibility.ADMIN", 1],
  ]
  for (const [f, motif, par, attendu] of corrections) {
    const s = fs.readFileSync(f, "utf8")
    let n = 0
    const t = s.replace(motif, (...a) => { n++; return par.replace(/\$(\d)/g, (_, i) => a[+i]) })
    if (n !== attendu) { console.error(`clome360 : ${f} : ${n} au lieu de ${attendu} (Documenso a changé ?)`); process.exit(1) }
    fs.writeFileSync(f, t)
  }
' || exit 1
echo "clome360 : verrou posé — documents confidentiels"

# 5. La sécurité de compte : un passage en tête du serveur.
R=/app/apps/remix/build/server/hono/server/router.js
node -e '
  const fs = require("fs"), f = process.argv[1], s = fs.readFileSync(f, "utf8")
  const repere = "app.use(\"/api/auth/*\", csrfMiddleware);".replace(/"/g, "\x27")
  if (!s.includes(repere)) process.exit(1)
  const refuses = ["/api/auth/two-factor/", "/api/auth/email-password/2fa", "/api/auth/email-password/update-password", "/api/auth/email-password/forgot-password", "/api/auth/email-password/reset-password"]
  const passage = `app.use(async (c, next) => {
  const chemin = c.req.path;
  if (chemin === "/settings/security" || chemin.startsWith("/settings/security/") || chemin.startsWith("/settings/security.")) return c.redirect("/settings/profile", 302);
  if (${JSON.stringify(refuses)}.some((p) => chemin.startsWith(p)) || (c.req.method === "DELETE" && chemin.startsWith("/api/auth/account/"))) return c.json({ error: "Géré par Clome360 ID." }, 403);
  if (chemin.startsWith("/api/") && (/Direct(Template|Link)/.test(chemin) || chemin.includes("/template/direct"))) return c.json({ error: "Lien public désactivé." }, 403);
  if (chemin.startsWith("/d/") || chemin.startsWith("/embed/direct/")) return c.notFound();
  const [, o, , page] = chemin.split("/");
  if (o === "o" && (page === "support" || page === "support.data")) return c.redirect("/", 302);
  await next();
});
`
  fs.writeFileSync(f, s.replace(repere, passage + repere))
' "$R" || { echo "clome360 : router.js introuvable ou changé (Documenso a changé ?)" >&2; exit 1; }
echo "clome360 : verrou posé — server/router.js"

# 4. L'interface. Les liens se reconnaissent à leur adresse (CSS ajoutée à la
# feuille principale) ; le bouton de la page des organisations, dessiné par son
# dialogue, et « Quitter » reçoivent la classe `hidden`, dans le client ET le
# rendu serveur (l'hydratation garde les attributs du serveur).
A=/app/apps/remix/build
CSS=$(ls "$A"/client/assets/app-*.css)
[ "$(echo "$CSS" | wc -l)" = 1 ] || { echo "clome360 : feuille principale introuvable (Documenso a changé ?)" >&2; exit 1; }
for lien in add-organisation add-team; do
  grep -rlq "action=$lien" "$A/client/assets" || { echo "clome360 : lien $lien introuvable (Documenso a changé ?)" >&2; exit 1; }
done
grep -q '/support`' "$A"/client/assets/app-header-*.js || { echo "clome360 : lien d'assistance introuvable (Documenso a changé ?)" >&2; exit 1; }
printf '%s' 'a[href*="action=add-organisation"],a[href*="action=add-team"],a[href^="/o/"][href*="/support"]{display:none!important}' >> "$CSS"
node -e '
  const fs = require("fs"), path = require("path")
  const masques = [
    // Le dialogue du client et celui de la console, rendus aussi au serveur.
    { nom: "créer une organisation", attendu: 4, motif: /className:\s*"flex-shrink-0"(,\s*variant:\s*"secondary",\s*children:[^}]{0,120}id:\s*"55yNvT")/g },
    { nom: "quitter l’organisation", attendu: 2, motif: /()(?=variant:\s*"destructive",\s*disabled:\s*[\w$]+\.original\.ownerUserId\s*===)/g, avant: true },
    // L’entrée « Sécurité » de la barre latérale et celle de la palette (Ctrl+K).
    { nom: "sécurité (barre latérale)", attendu: 2, vide: true, motif: /\{\s*key:\s*"security",\s*path:\s*"\/settings\/security",[\s\S]{0,120}?icon:\s*[\w$]+\s*\},/g },
    { nom: "sécurité (menu)", attendu: 2, vide: true, motif: /\{\s*id:\s*"settings-password",[\s\S]{0,200}?icon:\s*[\w$]+\s*\},/g },
    // La carte de la photo du profil (celles de l’équipe et de l’organisation restent).
    { nom: "photo du profil", attendu: 2, vide: true, motif: /\/\* @__PURE__ \*\/ jsx\(AvatarImageForm, \{\s*className: "mb-8 max-w-xl"\s*\}\),\s*|[\w$]+\.jsx\([\w$]+,\{className:"mb-8 max-w-xl"\}\),(?=[\w$]+\.jsx\([\w$]+,\{className:"mb-8 max-w-xl"\}\))/g },
    // La carte de suppression du compte, dernier enfant de la page du profil :
    // retirée, pas masquée. Reconnue par le bloc qui la précède côté client.
    { nom: "supprimer le compte", attendu: 2, motif: /(\{teamEmail:[\w$]+\}\)\}\)\}\)),[\w$]+\.jsx\([\w$]+,\{\}\)\]|,\s*\/\* @__PURE__ \*\/ jsx\(AccountDeleteDialog, \{\}\)\]/g, retire: true },
  ]
  for (const m of masques) {
    let n = 0
    for (const d of process.argv.slice(1)) {
      for (const e of fs.readdirSync(d)) {
        if (!e.endsWith(".js")) continue
        const f = path.join(d, e), s = fs.readFileSync(f, "utf8")
        const t = s.replace(m.motif, (_, r) => { n++; return m.vide ? "" : m.retire ? `${r ?? ""}]` : m.avant ? `className:"hidden",` : `className:"hidden"${r}` })
        if (t !== s) fs.writeFileSync(f, t)
      }
    }
    if (n !== m.attendu) { console.error(`clome360 : bouton « ${m.nom} » : ${n} au lieu de ${m.attendu} (Documenso a changé ?)`); process.exit(1) }
    console.log(`clome360 : bouton « ${m.nom} » masqué (${n})`)
  }
' "$A/client/assets" "$A/server/assets"

# 9. Le dialogue du lien public : plus rien à afficher, partout où il est appelé.
node -e '
  const fs = require("fs"), path = require("path")
  const [client, serveur] = process.argv.slice(1)
  const trouve = (d, f) => fs.readdirSync(d).filter((e) => f.test(e)).map((e) => path.join(d, e))
  const [fc, ...c2] = trouve(client, /^template-direct-link-badge-.*\.js$/)
  const [fs2, ...s2] = trouve(serveur, /^server-build-.*\.js$/)
  if (!fc || !fs2 || c2.length || s2.length) process.exit(1)
  const c = fs.readFileSync(fc, "utf8"), b = fs.readFileSync(fs2, "utf8")
  const cn = c.replace(/([\w$]+)=\(\{templateId:[\w$]+,directLink:[\w$]+,recipients:/, (m, nom) => `${nom}=()=>null,clome360Dialogue=${m.slice(nom.length + 1)}`)
  const bn = b.replace("const TemplateDirectLinkDialog = ({", "const TemplateDirectLinkDialog = () => null;\nconst clome360Dialogue = ({")
  if (cn === c || bn === b) process.exit(1)
  fs.writeFileSync(fc, cn); fs.writeFileSync(fs2, bn)
' "$A/client/assets" "$A/server/assets" || { echo "clome360 : dialogue du lien public introuvable (Documenso a changé ?)" >&2; exit 1; }
echo "clome360 : lien public de modèle retiré de l’interface"

# Le nom du profil en lecture seule, comme l'e-mail. Le champ se reconnaît dans
# la page du profil côté client, dans ProfileForm côté serveur (ce libellé sert
# ailleurs à d'autres formulaires, qui ne bougent pas).
node -e '
  const fs = require("fs"), path = require("path")
  const [client, serveur] = process.argv.slice(1)
  const profils = fs.readdirSync(client).filter((e) => /^profile-.*\.js$/.test(e))
  if (profils.length !== 1) process.exit(1)
  const fc = path.join(client, profils[0]); const c = fs.readFileSync(fc, "utf8")
  const cn = c.replace(/type:"text",\.\.\.([\w$]+)\}/, "type:\"text\",...$1,disabled:!0,className:\"bg-muted\"}")
  const builds = fs.readdirSync(serveur).filter((e) => e.startsWith("server-build-"))
  if (builds.length !== 1) process.exit(1)
  const fs2 = path.join(serveur, builds[0]); const b = fs.readFileSync(fs2, "utf8")
  const i = b.indexOf("const ProfileForm =")
  if (i < 0 || cn === c) process.exit(1)
  const fin = b.slice(i).replace("type: \"text\", ...field }", "type: \"text\", ...field, disabled: true, className: \"bg-muted\" }")
  if (fin === b.slice(i)) process.exit(1)
  fs.writeFileSync(fc, cn); fs.writeFileSync(fs2, b.slice(0, i) + fin)
' "$A/client/assets" "$A/server/assets" || { echo "clome360 : champ du nom introuvable (Documenso a changé ?)" >&2; exit 1; }
echo "clome360 : nom du profil en lecture seule"

# Le code injecté doit au moins se lire : une erreur ici empêcherait Sign de
# démarrer, autant qu'elle arrête le build.
H=/app/apps/remix/build/server/hono
for f in "$H/server/router.js" "$H/server/api/files/files.js" "$H/server/api/files/files.helpers.js" \
  "$H/packages/trpc/server/profile-router/router.js" "$(dirname "$F")/handle-oauth-callback-url.js" "$(dirname "$F")/clome360-identite.js" \
  "$H/packages/lib/server-only/envelope/update-envelope.js" "$H/packages/lib/server-only/folder/update-folder.js" "$A"/client/assets/template-direct-link-badge-*.js; do
  node --check "$f" || { echo "clome360 : code invalide dans $f" >&2; exit 1; }
done
echo "clome360 : code injecté relu"
