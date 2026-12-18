# Helm chart: backend

Nasadi backend (REST API) aplikacie TaskList.

## Instalacia

```bash
helm install backend charts/backend \
  --set mongoUrl="mongodb://root:<heslo>@mongodb:27017/?authSource=admin"
```

Zmena poctu replik:

```bash
helm upgrade backend charts/backend --reuse-values --set replicaCount=3
```

## Hodnoty

| Hodnota | Default | Popis |
|---|---|---|
| `replicaCount` | `2` | pocet podov (2 = vysoka dostupnost) |
| `image.repository` | `cyprich/onpk-backend` | image backendu |
| `image.tag` | `"1.0.0"` | verzia image |
| `appVersion` | `""` | verzia v paticke (`APP_VERSION`), prazdna = `image.tag` |
| `service.port` | `8080` | port Service |
| `mongoUrl` | `""` | connection string na MongoDB, **povinne**, ulozi sa do Secretu |
| `mongoDb` | `todos` | nazov databazy (`MONGO_DB`) |
| `resources` | vid `values.yaml` | requests a limits kontajnera |

## Vytvorene objekty

| Objekt | Meno | Popis |
|---|---|---|
| Deployment | `<release>` | `INSTANCE_NAME` = nazov podu, probes na `/healthz` |
| Service | `<release>` | ClusterIP, port 8080 |
| Secret | `<release>` | `mongoUrl` |
