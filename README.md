# Clome360 Sign — sources

**Clome360 Sign** est la signature électronique de la plateforme Clome360. Elle
repose sur [Documenso](https://github.com/documenso/documenso) Community
Edition, sous licence [AGPL-3.0](LICENSE). Ce dépôt publie nos modifications,
comme la licence le demande.

*Clome360 Sign is built on Documenso Community Edition (AGPL-3.0). This
repository holds the corresponding source of our modifications.*

## Contenu

- `image/Dockerfile` : l'image officielle de Documenso, épinglée par son
  empreinte, plus nos modifications.
- `image/clome360/` : nos modifications, appliquées à la construction de
  l'image (verrous, marque Clome360 Sign) ou au démarrage (certificat de
  scellement, compte technique, quotas). Chaque fichier explique ce qu'il
  change.

## Versions

Chaque image de Clome360 Sign mise en service porte une étiquette
`<version de Documenso>-<révision>`, par exemple `2.20.0-1a2b3c4`. La même
étiquette existe ici : ses sources sont celles de cette image.

Ce dépôt est mis à jour automatiquement à chaque nouvelle image. Il n'accepte
pas de contributions.

## Reconstruire l'image

```sh
docker build -t clome360-sign image
```

## Licence

AGPL-3.0, comme Documenso : voir [LICENSE](LICENSE).
