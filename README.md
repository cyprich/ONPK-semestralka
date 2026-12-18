# ONPK – semestrálna práca 2026/27

TODO: uvod, meno priezvisko, link na repo a dockerhub

## 1. Kontajnerizácia

Ako prve som si naklonoval GitHub repozitar [plectrum-engineering/fri-uniza-onpk](https://github.com/plectrum-engineering/fri-uniza-onpk) do priecinka [app/](./app)  

### 1.1 Dockerfile

Vytvoril som Dockerfile [pre frontend](./app/frontend/Dockerfile) a [pre backend](./app/backend/Dockerfile)  
Oba Dockerfiles su v zasade rovnake, lisia sa len exposed portom - ponechal som default hodnoty (`3000` pre frontend a `8080` pre backend)
- Base image `node:20-alpine` - mensia velkost (v porovnani s Debianom)
- Poradie vrstiev
    - Najprv sa kopiruje `package*.json` a instaluju zavislosti
    - Az potom sa kopiruju zdrojove kody 
    - Pri pripadnej zmene zdrojoveho kodu sa tak nemusia opatovne instalovat vsetky zavislosti
- Produkcne prostredie a zavislosti pomocou `NODE_ENV=production` a `npm install --omit=dev`
- Spustanie cez pouzivatela `node` namiesto `root`

### 1.2 Dockerignore

Pridal som [.dockerignore](./app/frontend/.dockerignore), kde som vypisal najbeznejsie subory a priecinky, ktore nie je potrebne kopirovat do docker image  
Su to napr. `node_modules`, `Dockerfile`, `.git`, `README.md` a subory s premennymi prostredia  
Vysledny image je tak mensi, a nedostanu sa tam subory s premennymi prostredia, ktore by mohli predstavovat bezpecnostne riziko  

Porovnaval som velkost image pred pridanim `.dockerignore` po jeho pridani  
Velkost sa zmensila o 5 MB (frontend) a 16 MB (backend), co nie je vela, ale myslim si ze je to kvoli tomu ze aplikacia nema vela dependencies (pri vacsej aplikacii by bol rozdiel vyraznejsi)  
Konkretne velkosti su uvedene v tabulke nizsie 

|image|bez `.dockerignore`|s `.dockerignore`|
|-|-|-|
|frontend|204 MB|199 MB|
|backend|226 MB|210 MB|

### 1.3 Build, Tag, Push

Nasledne som vytvoril tags a build pre jednotlive images a nahral som ich na DockerHub  
Pre tagy som pouzil semanticke verziovanie, a teda oznacenie verziou `1.0.0`  

Vysledne images: 
- [`cyprich/onpk-frontend:1.0.0`](https://hub.docker.com/repository/docker/cyprich/onpk-frontend/general)
- [`cyprich/onpk-backend:1.0.0`](https://hub.docker.com/repository/docker/cyprich/onpk-backend/general)

## 2. Helm

Vytvoril som 3 samostatne Helm charty v priecinku [charts/](./charts) - [mongodb](./charts/mongodb), [backend](./charts/backend) a [frontend](./charts/frontend)  
Kazdy chart sa instaluje ako samostatny release  

### 2.1 Struktura chartu

Vsetky charty maju rovnaku, co najjednoduchsiu strukturu:  

```
charts/<chart>/
├── Chart.yaml        # nazov a verzia chartu (semver)
├── values.yaml       # nastavitelne hodnoty a ich defaulty
├── README.md         # popis hodnot
└── templates/
    ├── deployment.yaml
    ├── service.yaml
    ├── secret.yaml   # iba mongodb a backend
    └── NOTES.txt     # vypise sa po instalacii (adresa, ako overit)
```

Vsetko, co sa moze menit (image, tag, pocet replik, typ Service, ...), je vo `values.yaml`, sablony iba hovoria, kam sa hodnota dosadi  
Vsetky objekty su oznacene standardnymi labels `app.kubernetes.io/name`, `instance`, `version` a `managed-by`  
Nazvy objektov su odvodene od nazvu release, preto charty instalujem ako `mongodb`, `backend` a `frontend`  

### 2.2 MongoDB

- Deployment s oficialnym image `mongo:7`, vzdy 1 replika (s `emptyDir` by kazda replika mala vlastne data)
- Data su v `emptyDir`, takze sa pri restarte podu stratia
- Service typu `ClusterIP` na porte `27017`
- Secret s menom a heslom, ktory si chart vytvori sam
    - heslo nie je v `values.yaml`, zadava sa pri instalacii cez `--set auth.password=...`
    - bez hesla instalacia zlyha (funkcia `required`)
    - heslo sa negeneruje nahodne, pretoze pri `helm upgrade` by sa vygenerovalo nove a backend by sa uz nepripojil

### 2.3 Backend

- Deployment s nastavitelnym poctom replik (`replicaCount`)
- Service typu `ClusterIP`, backend nie je dostupny zvonku klastra
- `MONGO_URL` obsahuje heslo, preto je ulozeny v Secrete a do kontajnera sa nacitava cez `secretKeyRef`
    - hodnota sa zadava iba pri instalacii cez `--set mongoUrl=...`, nie je v gite ani v ConfigMap-e
- `INSTANCE_NAME` sa nastavuje na nazov podu cez `fieldRef: metadata.name`, v paticke je tak vidno, ktora instancia odpovedala

### 2.4 Frontend

- Deployment s nastavitelnym poctom replik (`replicaCount`)
- Typ Service je hodnota `service.type` vo `values.yaml` (default `NodePort`), takze pri nasadeni do EKS staci zmenit jednu hodnotu, nie sablonu  
- Volitelne sa da nastavit pevny port cez `service.nodePort`, aby sa dal vopred povolit v Security Group na EC2
- `BACKEND_URL` je nazov Service backendu (`http://backend:8080`)
- `APP_VERSION` sa nastavuje z hodnoty `appVersion`, ak je prazdna, pouzije sa tag image (aby sa verzia v paticke a tag image nerozisli)

### 2.5 Resources a probes

Vsetky kontajnery maju nastavene `resources.requests` a `limits` (vo `values.yaml`)  
Doplnil som aj liveness a readiness probes:  

|chart|readiness|liveness|
|-|-|-|
|mongodb|`tcpSocket` na `27017`|`mongosh` prikaz `ping`|
|backend|`/healthz`|`/healthz`|
|frontend|`/healthz`|`/healthz`|

- MongoDB pri prvom spusteni vytvara pouzivatela a pocas toho bezi iba na `localhost`, TCP readiness probe preto pusti prevadzku az ked bezi skutocny server s autentifikaciou  
- Backend nema endpoint `/readyz`, preto obe probes pouzivaju `/healthz`  
- Liveness som overil tak, ze som proces backendu zmrazil (`SIGSTOP`) - pod najprv prestal byt Ready a po 3 neuspesnych pokusoch ho Kubernetes restartoval  

### 2.6 Nasadenie

```bash
minikube start

helm install mongodb charts/mongodb --set auth.password=<heslo>
helm install backend charts/backend --set mongoUrl="mongodb://root:<heslo>@mongodb:27017/?authSource=admin"
helm install frontend charts/frontend

minikube service frontend
```

### 2.7 Overenie

- V aplikacii sa da pridat uloha, oznacit ju ako splnenu a vymazat ju, stavovy riadok hlasi pripojenie
- Po zvyseni poctu replik backendu sa v paticke meni nazov instancie:

```bash
helm upgrade backend charts/backend --reuse-values --set replicaCount=3
```

Instancia sa meni iba pri pomalsom obnovovani stranky. Frontend drzi spojenie na backend niekolko sekund otvorene (keep-alive) a Kubernetes Service rozdeluje poziadavky az pri novom spojeni  
- Po `helm upgrade mongodb charts/mongodb --reuse-values` sa backend stale pripoji k databaze (heslo sa nezmenilo)
