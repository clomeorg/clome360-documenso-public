// L'étape Clome360 Sign de la déconnexion en chaîne du portail app.clome360.ch :
// GET /clome360/deconnexion?retour=<déconnexion du portail> ferme la session
// Documenso du navigateur, puis le renvoie au portail.
//
// Et l'entrée directe depuis la tuile : GET /clome360/connexion ouvre Sign sans
// la page de connexion. Déjà connecté : vers l'accueil. Sinon, le POST
// /api/auth/oauth/authorize/oidc que ferait le bouton « Clome360 ID », rejoué
// ici ; on suit son adresse Zitadel en retirant le `prompt=login` que Documenso
// impose (il ferait ressaisir le mot de passe malgré la session Zitadel), et
// on porte les cookies d'état et de vérification PKCE qu'il a posés.
//
// Pourquoi un serveur à part : Documenso ne se déconnecte que par
// POST /api/auth/signout, et sa CSP (nonce + 'strict-dynamic', posée jusque sur
// les fichiers statiques) interdit toute page à nous qui ferait ce POST en
// JavaScript. Ce petit serveur, sans dépendance, tourne dans un second
// conteneur du pod (même image) : l'Ingress lui envoie /clome360/deconnexion,
// il rejoue le POST sur Documenso par localhost avec le cookie du navigateur et
// l'Origin attendu, puis répond par une redirection qui porte l'effacement du
// cookie que Documenso a renvoyé.
//
// Le retour n'est suivi que vers la déconnexion d'un portail connu (pas de
// redirection ouverte) ; sinon, la page de connexion de Sign. La session
// Zitadel, elle, est fermée par le portail en fin de chaîne.
import http from 'node:http';

const PORT = Number(process.env.DECONNEXION_PORT ?? 3001);
const DOCUMENSO = process.env.DECONNEXION_DOCUMENSO_URL ?? 'http://127.0.0.1:3000';
const ORIGINE = new URL(process.env.NEXT_PUBLIC_WEBAPP_URL ?? 'http://localhost:3000').origin;
const PORTAILS = (process.env.DECONNEXION_PORTAILS ?? 'https://app.clome360.ch,https://app-npd.clome360.ch')
  .split(',')
  .map((s) => s.trim())
  .filter(Boolean);

function retourAutorise(brut) {
  try {
    const u = new URL(brut);
    if (PORTAILS.includes(u.origin) && u.pathname === '/api/auth/logout') return u.href;
  } catch {}
  return null;
}

async function connexion(req, res) {
  let location = '/signin';
  let cookies = [];
  try {
    if (req.headers.cookie) {
      const s = await fetch(`${DOCUMENSO}/api/auth/session`, { headers: { Cookie: req.headers.cookie } });
      if (s.ok && (await s.json())?.user) location = '/';
    }
    if (location !== '/') {
      const r = await fetch(`${DOCUMENSO}/api/auth/oauth/authorize/oidc`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Origin: ORIGINE },
        body: '{}',
      });
      if (!r.ok) throw new Error(`authorize : ${r.status}`);
      const cible = new URL((await r.json()).redirectUrl);
      cible.searchParams.delete('prompt');
      location = cible.href;
      cookies = r.headers.getSetCookie();
    }
  } catch (e) {
    console.error('clome360 : connexion directe impossible —', e.message);
  }
  res.writeHead(302, { Location: location, 'Cache-Control': 'no-store', 'Set-Cookie': cookies });
  res.end();
}

const serveur = http.createServer(async (req, res) => {
  const url = new URL(req.url ?? '/', 'http://x');

  if (url.pathname === '/clome360/sante') {
    res.writeHead(200, { 'Content-Type': 'text/plain' }).end('ok');
    return;
  }
  if (url.pathname === '/clome360/connexion' && req.method === 'GET') {
    await connexion(req, res);
    return;
  }
  if (url.pathname !== '/clome360/deconnexion' || req.method !== 'GET') {
    res.writeHead(404).end();
    return;
  }

  let cookies = [];
  if (req.headers.cookie) {
    try {
      // Sans session, Documenso répond 401 : rien à fermer, on rend la main.
      const r = await fetch(`${DOCUMENSO}/api/auth/signout`, {
        method: 'POST',
        headers: { Cookie: req.headers.cookie, Origin: ORIGINE },
        redirect: 'manual',
      });
      cookies = r.headers.getSetCookie();
    } catch (e) {
      console.error('clome360 : déconnexion impossible —', e.message);
    }
  }

  res.writeHead(302, {
    Location: retourAutorise(url.searchParams.get('retour')) ?? '/signin',
    'Cache-Control': 'no-store',
    'Set-Cookie': cookies,
  });
  res.end();
});

serveur.listen(PORT, () => console.log(`clome360 : connexion directe et déconnexion en chaîne sur :${PORT}`));
