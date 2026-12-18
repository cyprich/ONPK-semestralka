# Helm chart: frontend

Nasadi frontend (webove rozhranie) aplikacie TaskList. Frontend preposiela
poziadavky na `/api` na backend, von z klastra sa vystavuje iba on.

## Instalacia

```bash
helm install frontend charts/frontend
```

Iny typ Service (napr. Amazon EKS):

```bash
helm install frontend charts/frontend --set service.type=LoadBalancer
```

## Hodnoty

| Hodnota | Default | Popis |
|---|---|---|
| `replicaCount` | `2` | pocet podov (2 = vysoka dostupnost) |
| `image.repository` | `cyprich/onpk-frontend` | image frontendu |
| `image.tag` | `"1.0.0"` | verzia image |
| `appVersion` | `""` | verzia v paticke (`APP_VERSION`), prazdna = `image.tag` |
| `backendUrl` | `http://backend:8080` | adresa Service backendu (`BACKEND_URL`) |
| `service.type` | `NodePort` | typ Service: `NodePort`, `LoadBalancer`, `ClusterIP` |
| `service.port` | `3000` | port Service |
| `service.nodePort` | `""` | pevny NodePort (30000-32767), prazdny = automaticky |
| `resources` | vid `values.yaml` | requests a limits kontajnera |

## Vytvorene objekty

| Objekt | Meno | Popis |
|---|---|---|
| Deployment | `<release>` | probes na `/healthz` |
| Service | `<release>` | typ podla `service.type`, port 3000 |
