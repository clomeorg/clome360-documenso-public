// La marque Clome360 Sign, posée au BUILD de l'image sur le Documenso
// officiel (comme verrous.sh) : logos, favicons, nom de l'application, textes
// de l'interface et des e-mails. Décision du 31 octobre 2026 : branding
// complet, et le logo de chaque client sur ses e-mails et certificats (option
// allowCustomBranding, posée par le portail).
//
// Chaque remplacement dit combien de fois il doit s'appliquer AU MOINS : si
// une montée de Documenso a déplacé le code, le build échoue — relire le
// fichier visé, ne pas retirer le contrôle.
//
// AGPL : la mention « basé sur Documenso (AGPL-3.0) » et le lien vers nos
// sources restent visibles — pied des e-mails, et pastille en bas de la page
// de signature (affichée même avec hidePoweredBy). Les notices de licence de
// Documenso ne sont pas touchées ; sa marque et son logo ne sont plus montrés.
import { copyFileSync, existsSync, readdirSync, readFileSync, writeFileSync } from 'node:fs'
import path from 'node:path'

// Chemins de l'image ; surchargeables pour un essai à blanc hors image.
const APP = process.env.CLOME360_BUILD ?? '/app/apps/remix/build'
const CLIENT = `${APP}/client`
const SERVEUR = `${APP}/server`
const HONO = `${SERVEUR}/hono/packages`
const MARQUE = process.env.CLOME360_MARQUE ?? '/app/apps/remix/clome360/marque'

const NOM = 'Clome360 Sign'
// Le dépôt public des sources (clome360-documenso-public), pas celui-ci, privé.
const SOURCES = 'https://github.com/clomeorg/clome360-documenso-public'
const LOGO = '/static/clome360-sign-logo.png'
const ICONE = '/static/clome360-sign-icone.png'

let total = 0

/** Les fichiers d'un dossier dont le nom correspond. */
function fichiers(dossier, motif) {
  const liste = readdirSync(dossier)
    .filter((f) => motif.test(f))
    .map((f) => path.join(dossier, f))
  if (!liste.length) throw new Error(`clome360 : aucun fichier ${motif} dans ${dossier}`)
  return liste
}

/**
 * Remplace dans un ou plusieurs fichiers ; `min` : nombre minimal de
 * remplacements sur l'ensemble (0 : facultatif).
 */
function remplacer(cibles, avant, apres, min = 1, libelle = String(avant)) {
  let n = 0
  for (const f of [].concat(cibles)) {
    const t = readFileSync(f, 'utf8')
    let compte = 0
    const r =
      typeof avant === 'string'
        ? t.split(avant).join(apres)
        : t.replace(avant, (...m) => {
            compte++
            return typeof apres === 'function' ? apres(...m) : apres.replace(/\$(\d)/g, (_, i) => m[Number(i)] ?? '')
          })
    if (typeof avant === 'string') compte = t.split(avant).length - 1
    if (compte) writeFileSync(f, r)
    n += compte
  }
  if (n < min) throw new Error(`clome360 : « ${libelle} » trouvé ${n} fois, au moins ${min} attendu(s)`)
  total += n
  return n
}

// 1. Les images : favicons, icônes d'application, logos des e-mails et de
// l'en-tête, image de partage. Les noms à empreinte (assets/logo-<h>.png)
// sont gardés : le code les cite.
const copies = [
  ['favicon.ico', 'favicon.ico'],
  ['favicon-16x16.png', 'favicon-16x16.png'],
  ['favicon-32x32.png', 'favicon-32x32.png'],
  ['apple-touch-icon.png', 'apple-touch-icon.png'],
  ['android-chrome-192x192.png', 'android-chrome-192x192.png'],
  ['android-chrome-512x512.png', 'android-chrome-512x512.png'],
  ['opengraph-image.jpg', 'opengraph-image.jpg'],
  ['logo-courriel.png', 'static/logo.png'],
  ['logo.png', LOGO.slice(1)],
  ['icone.png', ICONE.slice(1)],
]
for (const [de, vers] of copies) copyFileSync(path.join(MARQUE, de), path.join(CLIENT, vers))
for (const f of fichiers(`${CLIENT}/assets`, /^logo-[\w-]+\.png$/)) copyFileSync(path.join(MARQUE, 'logo.png'), f)
for (const f of fichiers(`${CLIENT}/assets`, /^logo_icon-[\w-]+\.png$/)) copyFileSync(path.join(MARQUE, 'icone.png'), f)

const manifeste = JSON.parse(readFileSync(`${CLIENT}/site.webmanifest`, 'utf8'))
writeFileSync(
  `${CLIENT}/site.webmanifest`,
  JSON.stringify({ ...manifeste, name: NOM, short_name: NOM, theme_color: '#27a69b' }, null, 2),
)

// 2. Les composants du logo (SVG de Documenso en ligne) : une image à nous.
// Côté navigateur (fichiers séparés, minifiés) ET côté serveur (rendu SSR) :
// les deux doivent rendre la même chose.
for (const [motif, src] of [
  [/^branding-logo-(?!icon)[\w-]+\.js$/, LOGO],
  [/^branding-logo-icon-[\w-]+\.js$/, ICONE],
]) {
  remplacer(
    fichiers(`${CLIENT}/assets`, motif),
    /^(import\{j as (\w+)\}from"[^"]+";)const (\w+)=\(\{\.\.\.(\w+)\}\)=>[\s\S]*;export\{\3 as (\w+)\};?\s*$/,
    (_, imp, j, nom, props, exp) =>
      `${imp}const ${nom}=({...${props}})=>${j}.jsx("img",{src:"${src}",alt:"${NOM}",...${props}});export{${nom} as ${exp}};`,
    1,
    `composant ${src}`,
  )
}
const serveurBuild = fichiers(`${SERVEUR}/assets`, /^server-build-[\w-]+\.js$/)
for (const [composant, src] of [
  ['BrandingLogo', LOGO],
  ['BrandingLogoIcon', ICONE],
]) {
  remplacer(
    serveurBuild,
    new RegExp(`const ${composant} = \\(\\{\\n  \\.\\.\\.props\\n\\}\\) => \\{\\n  return [\\s\\S]*?\\n\\};\\n`),
    `const ${composant} = ({\n  ...props\n}) => {\n  return /* @__PURE__ */ jsx("img", { src: "${src}", alt: "${NOM}", ...props });\n};\n`,
    1,
    `composant serveur ${composant}`,
  )
}

// 3. Les balises meta et les titres d'onglet (« … - Documenso »).
const meta = [...fichiers(`${CLIENT}/assets`, /^meta-[\w-]+\.js$/), ...serveurBuild]
const DESCRIPTION =
  'Clome360 Sign : la signature électronique de tes documents, hébergée en Suisse, par Clome.'
remplacer(meta, /Join Documenso, the open signing infrastructure[^"]*/g, DESCRIPTION, 2, 'description')
remplacer(meta, '- Documenso`', `- ${NOM}\``, 2, 'suffixe de titre')
remplacer(meta, /: "Documenso"(\s*\})/g, `: "${NOM}"$1`, 0)
remplacer(meta, ':"Documenso"}', `:"${NOM}"}`, 0)
remplacer(meta, /"Documenso, open source, DocuSign alternative[^"]*"/g, `"${NOM}, Clome360, signature électronique"`, 2, 'keywords')
remplacer(meta, '"Documenso, Inc."', '"Clome"', 2, 'auteur')
remplacer(meta, '"Documenso - The Open Source DocuSign Alternative"', `"${NOM}"`, 2, 'og:title')
remplacer(meta, '"@documenso"', '""', 2, 'twitter:site')
const partage = [...fichiers(`${CLIENT}/assets`, /^share\._slug-[\w-]+\.js$/), ...serveurBuild]
remplacer(partage, '"Documenso - Share"', `"${NOM}"`, 2, 'partage : titre')
remplacer(partage, '"I just signed a document in style with Documenso!"', `"Document signé avec ${NOM}."`, 2)
remplacer(partage, '"Documenso - Join the open source signing revolution"', `"${NOM}"`, 2)
remplacer(partage, '"I just signed with Documenso!"', `"Document signé avec ${NOM}."`, 2)

// 4. Textes en dur de l'interface : textes alternatifs des logos, choix
// « Documenso » de l'expéditeur (adresse par défaut de la plateforme),
// copyright. Restent en « Documenso » : les écrans d'offres payantes
// (upsell), l'intégration embarquée et les libellés d'administration des
// claims — hors de vue des clients.
const clientJs = fichiers(`${CLIENT}/assets`, /\.js$/)
const serveurJs = [...fichiers(`${SERVEUR}/assets`, /\.js$/)]
const honoJs = []
;(function parcourir(d) {
  for (const e of readdirSync(d, { withFileTypes: true })) {
    const p = path.join(d, e.name)
    if (e.isDirectory()) parcourir(p)
    else if (e.name.endsWith('.js')) honoJs.push(p)
  }
})(`${SERVEUR}/hono`)
remplacer([...clientJs, ...serveurJs, ...honoJs], /alt: ?"Documenso Logo"/g, (m) => m.replace('Documenso Logo', NOM), 4, 'alt du logo')
remplacer([...clientJs, ...serveurJs], /children: ?"Documenso"/g, (m) => m.replace('Documenso', NOM), 2, 'expéditeur par défaut')
remplacer([...clientJs, ...serveurJs, ...honoJs], /alt: ?"Documenso"/g, (m) => m.replace('Documenso', NOM), 2, 'alt des images d’e-mail')
// Le pied du menu mobile : « © <année> Documenso, Inc. ».
remplacer([...clientJs, ...serveurJs], '" Documenso, Inc."', '" Clome"', 2, 'copyright du menu')

// 5. La pastille de la page de signature : vers nos sources, et toujours
// affichée (c'est la mention AGPL que voient les signataires externes).
remplacer(
  clientJs,
  /!\w+&&(\w+\.jsxs\("a",\{href:)"https:\/\/documenso\.com"/g,
  `$1"${SOURCES}"`,
  1,
  'pastille (navigateur)',
)
remplacer(
  serveurBuild,
  /!hidePoweredBy && (\/\* @__PURE__ \*\/ jsxs\("a", \{ href: )"https:\/\/documenso\.com"/g,
  `$1"${SOURCES}"`,
  1,
  'pastille (serveur)',
)

// 6. Le pied des e-mails, sans marque de client : notre nom et la mention AGPL
// à la place de l'adresse de Documenso, Inc.
const courriels = [
  ...fichiers(`${SERVEUR}/assets`, /^render-email-with-i18n-[\w-]+\.js$/),
  `${HONO}/email/template-components/template-footer.js`,
]
remplacer(courriels, '"Documenso, Inc."', `"${NOM} — Clome"`, 2, 'pied des e-mails')
remplacer(
  courriels,
  '"2261 Market Street, #5211, San Francisco, CA 94114, USA"',
  `"Basé sur Documenso (AGPL-3.0) — sources : ${SOURCES}"`,
  2,
  'adresse du pied des e-mails',
)

// 7. Noms techniques montrés aux personnes : expéditeur par défaut (la
// variable NEXT_PRIVATE_SMTP_FROM_NAME prime), émetteur TOTP, nom de la
// passkey, raison de signature du PDF par défaut.
const serveurTout = [...serveurJs, ...honoJs]
remplacer(serveurTout, /(env\(["']NEXT_PRIVATE_SMTP_FROM_NAME["']\) \|\| )["']Documenso["']/g, `$1"${NOM}"`, 2, 'expéditeur')
remplacer(serveurTout, /ISSUER = ["']Documenso["']/g, `ISSUER = "${NOM}"`, 1, 'émetteur TOTP')
remplacer(serveurTout, /ISSUER = ["']Documenso Email 2FA["']/g, `ISSUER = "${NOM}"`, 0)
remplacer(serveurTout, /rpName: ["']Documenso["']/g, `rpName: "${NOM}"`, 1, 'passkey')
remplacer(serveurTout, /\|\| ["']Signed by Documenso["']/g, `|| "Signé avec ${NOM}"`, 1, 'raison de signature')

// 8. Le français par défaut : langue de repli quand le navigateur n'en donne
// aucune qu'on connaisse, et langue des documents des nouvelles organisations.
remplacer(serveurTout, /lang: languages\[0\] \|\| APP_I18N_OPTIONS\.sourceLang/g, 'lang: languages[0] || "fr"', 1, 'langue de repli')
remplacer(serveurTout, /documentLanguage: ["']en["']/g, 'documentLanguage: "fr"', 1, 'langue des documents')

// 9. Les traductions (translations/<langue>/web.mjs pour les e-mails, et les
// copies du rendu serveur et du navigateur : assets/web-<h>.js) : « Documenso » devient Clome360 Sign, sauf les messages
// sur la licence Documenso (administration de l'instance). La pastille
// « Propulsé par » devient la mention AGPL.
const catalogues = [
  ...readdirSync(`${HONO}/lib/translations`)
    .map((l) => `${HONO}/lib/translations/${l}/web.mjs`)
    .filter((f) => existsSync(f)),
  ...fichiers(`${CLIENT}/assets`, /^web-[\w-]+\.js$/),
  ...fichiers(`${SERVEUR}/assets`, /^web-[\w-]+\.js$/),
].filter((f) => readFileSync(f, 'utf8').includes('g2UNkE'))
if (catalogues.length < 10) throw new Error(`clome360 : ${catalogues.length} catalogues de traduction seulement`)
// Une occurrence est gardée si le message (entre deux guillemets) parle de
// licence.
remplacer(
  catalogues,
  /Documenso/g,
  (m, decalage, texte) => {
    const debut = texte.lastIndexOf('"', decalage)
    const fin = texte.indexOf('"', decalage)
    return /licen[cs]e/i.test(texte.slice(debut, fin)) ? m : NOM
  },
  100,
  'traductions',
)
for (const f of catalogues) {
  const fr = f.includes('/translations/fr/') || readFileSync(f, 'utf8').includes('Propulsé par')
  const mention = fr ? 'Basé sur Documenso (AGPL-3.0) · sources' : 'Based on Documenso (AGPL-3.0) · source code'
  remplacer(f, /(\\*"g2UNkE\\*":\[\\*")[^"\\]*(\\*"\])/g, `$1${mention}$2`, 1, `mention AGPL (${path.basename(path.dirname(f))}/${path.basename(f)})`)
}

console.log(`clome360 : marque posée (${total} remplacements)`)
