// L'identité vient de Zitadel : à chaque connexion OIDC, le nom et la photo du
// compte sont repris du jeton. Copié au build à côté du rappel OIDC de Documenso
// (verrous.sh), d'où ses chemins relatifs. Un échec ne bloque jamais la
// connexion : le compte garde ce qu'il avait, et la prochaine connexion rattrape.
import { setAvatarImage } from '../../../../lib/server-only/profile/set-avatar-image.js';
import { optimiseAvatar } from '../../../../lib/utils/images/avatar.js';
import { prisma } from '../../../../prisma/index.js';

const TAILLE_MAX = 5 * 1024 * 1024;

// La photo n'est lue que sur Zitadel lui-même (origine du well-known), jamais à
// une adresse quelconque.
const lirePhoto = async (adresse) => {
  const zitadel = new URL(process.env.NEXT_PRIVATE_OIDC_WELL_KNOWN).origin;
  if (new URL(adresse).origin !== zitadel) throw new Error(`photo hors de Zitadel : ${adresse}`);
  const r = await fetch(adresse, { redirect: 'error', signal: AbortSignal.timeout(5000) });
  if (!r.ok) throw new Error(`photo : HTTP ${r.status}`);
  if (!(r.headers.get('content-type') ?? '').startsWith('image/')) throw new Error('photo : pas une image');
  const octets = Buffer.from(await r.arrayBuffer());
  if (octets.length > TAILLE_MAX) throw new Error('photo : trop lourde');
  return octets.toString('base64');
};

export const synchroniserIdentite = async ({ userId, name, picture }) => {
  try {
    const compte = await prisma.user.findUnique({
      where: { id: userId },
      select: { name: true, avatarImage: { select: { bytes: true } } },
    });
    if (!compte) return;

    if (name && name !== compte.name) {
      await prisma.user.update({ where: { id: userId }, data: { name } });
    }

    if (!picture) {
      if (compte.avatarImage) await setAvatarImage({ userId, target: { type: 'user' }, bytes: null });
      return;
    }
    const photo = await lirePhoto(picture);
    // Rien à écrire si la photo n'a pas changé (même traitement que Documenso).
    const optimisee = (await optimiseAvatar(photo)).toString('base64');
    if (optimisee !== compte.avatarImage?.bytes) {
      await setAvatarImage({ userId, target: { type: 'user' }, bytes: photo });
    }
  } catch (e) {
    console.error('clome360 : identité non reprise de Zitadel :', e instanceof Error ? e.message : e);
  }
};
