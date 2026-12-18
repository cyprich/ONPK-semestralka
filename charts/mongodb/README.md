# Helm chart: mongodb

Nasadi MongoDB (oficialny image `mongo:7`) pre aplikaciu TaskList.

## Instalacia

```bash
helm install mongodb charts/mongodb --set auth.password=<heslo>
```

Pri upgrade treba zadat rovnake heslo (alebo `--reuse-values`), inak sa
backend nepripoji:

```bash
helm upgrade mongodb charts/mongodb --reuse-values
```

## Hodnoty

| Hodnota | Default | Popis |
|---|---|---|
| `image.repository` | `mongo` | image MongoDB |
| `image.tag` | `"7"` | verzia image |
| `service.type` | `ClusterIP` | typ Service |
| `service.port` | `27017` | port Service |
| `auth.username` | `root` | meno root pouzivatela |
| `auth.password` | `""` | heslo, **povinne**, zadava sa pri instalacii |
| `resources` | vid `values.yaml` | requests a limits kontajnera |

## Vytvorene objekty

| Objekt | Meno | Popis |
|---|---|---|
| Deployment | `<release>` | 1 replika, data v `emptyDir`, readiness `tcpSocket`, liveness `mongosh ping` |
| Service | `<release>` | ClusterIP, port 27017 |
| Secret | `<release>` | `username`, `password` |
