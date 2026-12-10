// Ce que Clome360 Sign exige dans la base de Documenso, posé à chaque démarrage
// (demarrage.sh), après les migrations. Idempotent.
//
// 1. Le compte technique admin (SYNC_EMAIL, SYNC_PASSWORD) : par lui, le portail
//    app.clome360.ch crée l'organisation Documenso de chaque client, en devient
//    propriétaire, y invite et en retire les comptes selon leurs licences, et
//    règle son offre (quotas). Les routes d'administration de Documenso
//    n'acceptent qu'une session : il se connecte par e-mail et mot de passe,
//    par le Service interne — le WAF ferme /api/auth/email-password/* au public.
//
// 2. Seules les organisations clientes envoient des documents. Documenso donne
//    à chaque compte une « Personal Organisation » et laisse chacun créer des
//    organisations gratuites ; la parade sans licence (constatée en local le
//    13 octobre 2026) est un quota de documents nul :
//    - sur l'offre `free`, recopiée dans chaque organisation à sa création —
//      y compris celles du portail, qui règle ensuite la sienne ;
//    - sur toute organisation dont le compte technique n'est pas propriétaire,
//      pour celles qui existaient avant ce réglage.
import bcrypt from '@node-rs/bcrypt';
import { PrismaClient } from '@prisma/client';

const email = (process.env.SYNC_EMAIL ?? 'sync@clome360.ch').toLowerCase();
const motDePasse = process.env.SYNC_PASSWORD;

if (!motDePasse) {
  console.error('clome360 : SYNC_PASSWORD est requis.');
  process.exit(1);
}

const prisma = new PrismaClient();

try {
  // ─── 1. Le compte technique ────────────────────────────────────────────────
  const existant = await prisma.user.findUnique({ where: { email } });

  // Même coût que Documenso (SALT_ROUNDS = 12). Le hachage n'est réécrit que
  // si le mot de passe a changé : rejouer le démarrage ne touche à rien.
  const aJour = existant?.password && bcrypt.compareSync(motDePasse, existant.password);

  const sync = await prisma.user.upsert({
    where: { email },
    create: {
      email,
      name: 'Clome360 Sync',
      password: bcrypt.hashSync(motDePasse, 12),
      emailVerified: new Date(),
      roles: ['ADMIN', 'USER'],
      source: 'clome360',
    },
    update: {
      ...(aJour ? {} : { password: bcrypt.hashSync(motDePasse, 12) }),
      emailVerified: existant?.emailVerified ?? new Date(),
      roles: ['ADMIN', 'USER'],
      disabled: false,
    },
  });

  console.log(`clome360 : compte technique ${email} (${existant ? (aJour ? 'inchangé' : 'mot de passe mis à jour') : 'créé'}).`);

  // ─── 2. Quota nul hors des organisations clientes ──────────────────────────
  const offreGratuite = await prisma.subscriptionClaim.updateMany({
    // NULL = illimité : `NOT 0` seul l'exclurait (NULL n'est jamais comparé).
    where: { id: 'free', OR: [{ documentQuota: null }, { documentQuota: { not: 0 } }] },
    data: { documentQuota: 0 },
  });

  const bridees = await prisma.organisationClaim.updateMany({
    where: {
      organisation: { ownerUserId: { not: sync.id } },
      OR: [{ documentQuota: null }, { documentQuota: { not: 0 } }],
    },
    data: { documentQuota: 0 },
  });

  console.log(
    `clome360 : offre free ${offreGratuite.count ? 'bridée' : 'déjà bridée'} ; ${bridees.count} organisation(s) hors clients bridée(s).`,
  );

  // ─── 3. Documents confidentiels dans les organisations clientes ────
  // Chacun ne voit que ses documents et ceux qu'il doit signer. L'équipe hérite
  // de son organisation (null). Rejoué à chaque démarrage : converge même si un
  // réglage a bougé, documents, modèles et dossiers compris.
  const clientes = { organisation: { ownerUserId: sync.id } };
  const reglages = await prisma.organisationGlobalSettings.updateMany({
    where: { organisation: { ownerUserId: sync.id }, documentVisibility: { not: 'ADMIN' } },
    data: { documentVisibility: 'ADMIN' },
  });
  const equipes = await prisma.teamGlobalSettings.updateMany({
    where: { team: clientes, documentVisibility: { not: null } },
    data: { documentVisibility: null },
  });
  const enveloppes = await prisma.envelope.updateMany({
    where: { team: clientes, visibility: { not: 'ADMIN' } },
    data: { visibility: 'ADMIN' },
  });
  const dossiers = await prisma.folder.updateMany({
    where: { team: clientes, visibility: { not: 'ADMIN' } },
    data: { visibility: 'ADMIN' },
  });
  console.log(
    `clome360 : confidentialité : ${reglages.count} organisation(s), ${equipes.count} équipe(s), ${enveloppes.count} enveloppe(s), ${dossiers.count} dossier(s) mis à ADMIN`,
  );
} finally {
  await prisma.$disconnect();
}
