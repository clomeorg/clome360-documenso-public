# Clome360 Sign pour le cluster (clome360-k8s-platform, Application
# clome360-documenso-npd), publié sur ghcr.io/clomeorg/clome360-documenso —
# paquet PRIVÉ (D-050).
#
# L'image officielle de Documenso (Community Edition, AGPL-3.0), plus un
# démarrage à nous (clome360/demarrage.sh) qui :
#   - assemble le certificat de scellement PKCS#12 à partir des secrets PEM
#     (aucun fichier à monter) ;
#   - joue les migrations, comme le start.sh officiel ;
#   - pose ce que Clome360 Sign exige en base (clome360/configurer.mjs) : le
#     compte technique sync@clome360.ch, et un quota nul pour toute
#     organisation qui n'est pas une organisation cliente ;
# clome360/verrous.sh, appliqué au build (webhooks et jetons d'API réservés au
# compte technique) ; clome360/marque.mjs, appliqué au build aussi (la marque
# Clome360 Sign : logos, favicons, nom, textes de l'interface et des e-mails,
# français par défaut ; visuels dans clome360/marque/, générés par
# outils/marque.mjs) ; et clome360/deconnexion.mjs, l'entrée directe depuis la tuile et l'étape Sign de la déconnexion en chaîne du
# portail, lancé dans un second conteneur du pod (clome360-k8s-platform).
#
# Monter de version : changer la ligne FROM (tag ET empreinte), relire les
# notes de version (schéma des organisations, claims, routes d'administration
# dont dépend le portail), construire (verrous.sh et marque.mjs disent ce qui
# a bougé), puis changer l'étiquette dans
# clome360-k8s-platform. Les migrations se jouent au démarrage.
#
# AGPL : nos modifications (ce répertoire) sont publiées à chaque image dans
# clome360-documenso-public (workflow Image, job sources) — à garder en tête
# avant d'y mettre quoi que ce soit de privé.
FROM documenso/documenso:v2.20.0@sha256:05d2ede9fb87bfd8eedc11d81b8bdee43c3e775ea46c4fb64973153ca5ef8eb8

COPY --chown=nodejs:nogroup clome360 /app/apps/remix/clome360

# Les verrous (clome360/verrous.sh) : webhooks et jetons d'API, création
# d'organisations et d'équipes, invitations, réservés au compte technique ; pas
# d'organisation personnelle ; l'interface sans ces entrées.
RUN sh /app/apps/remix/clome360/verrous.sh

# La marque (clome360/marque.mjs) : Clome360 Sign à la place de Documenso, avec
# la mention AGPL et le lien vers nos sources. Échoue si Documenso a changé.
RUN node /app/apps/remix/clome360/marque.mjs

# Le point d'entrée officiel (docker-entrypoint.sh de Node) est gardé ; seule la
# commande change.
CMD ["sh", "/app/apps/remix/clome360/demarrage.sh"]
