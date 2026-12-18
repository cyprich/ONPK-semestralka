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

## 3. CI/CD

Pre CI/CD som pouzil Tekton, ktory bezi priamo v Kubernetes klastri (minikube)  
Na build images som pouzil Buildah, ktory nepotrebuje Docker daemon  
Vsetky definicie su v priecinku [tekton/](./tekton)  

### 3.1 Struktura

|subor|obsah|
|-|-|
|[01-rbac.yaml](./tekton/01-rbac.yaml)|ServiceAccount `pipeline-sa`, Role a RoleBinding|
|[02-pipeline.yaml](./tekton/02-pipeline.yaml)|samotna pipeline `onpk-pipeline`|
|[03-pipelinerun.yaml](./tekton/03-pipelinerun.yaml)|spustenie pipeline pre konkretny git tag|

Okrem toho pipeline pouziva 2 tasky z Tekton katalogu: `git-clone` a `buildah` (verzia 0.9)  

### 3.2 Pipeline

```
fetch-source -> get-version -> build-backend  -> deploy
                            -> build-frontend ->
```

- `fetch-source` - naklonuje tento repozitar z GitHubu pre dany git tag do zdielaneho workspace (PVC)
- `get-version` - zisti verziu z git tagu (vid 3.6)
- `build-backend`, `build-frontend` - Buildah zostavi image podla Dockerfile a pushne ho na Docker Hub, oba bezia paralelne
- `deploy` - nasadi `mongodb`, `backend` a `frontend` cez `helm upgrade --install` s chartmi z [charts/](./charts), spusti sa az ked su oba images na Docker Hube

Pipeline ma jeden povinny parameter `git-tag` (napr. `v1.0.2`), z ktoreho sa zisti verzia (`1.0.2`)  
Verzia sa pouzije ako tag oboch images aj ako `APP_VERSION`  
Do Helmu sa odovzdava cez `--set image.tag=...` a `--set appVersion=...`  
Tag `latest` sa nepouziva, kazde spustenie ma vlastnu verziu a Kubernetes tak vzdy stiahne novy image  

### 3.3 Prihlasovacie udaje a prava

Citlive udaje su ulozene iba v Kubernetes Secretoch, ktore nie su v gite a vytvaraju sa rucne pred prvym spustenim:  

- `dockerhub-credentials` - Docker Hub access token (nie heslo k uctu)
    - je pripojeny k ServiceAccountu `pipeline-sa`, Tekton ho v kazdom kroku zapise do `~/.docker/config.json`, odkial ho Buildah precita pri pushi
    - pre pipeline som vytvoril samostatny token, aby sa dal v pripade potreby zrusit bez vplyvu na ine pouzitie
- `mongodb-credentials` - heslo do MongoDB
    - `deploy` krok ho nacita do premennej prostredia cez `secretKeyRef` a odovzda ho chartom `mongodb` (`auth.password`) a `backend` (`mongoUrl`)
    - heslo sa nevypisuje do logov (overene)

Pipeline nasadzuje do klastra, v ktorom sama bezi, takze nepotrebuje kubeconfig  
Prava ma cez ServiceAccount `pipeline-sa` a Role `pipeline-deployer`, ktora povoluje iba to, co Helm potrebuje v namespace `default`:  

- Deployments, Services a Secrets (Helm si do Secretov uklada aj informacie o releasoch) - vytvaranie a uprava
- Pods, ReplicaSets a Events - iba citanie (`helm --wait` sleduje, ci su nove pody pripravene)

### 3.4 Spustenie

Jednorazova priprava (Tekton, katalogove tasky, Secrety):  

```bash
kubectl apply -f https://infra.tekton.dev/tekton-releases/pipeline/previous/v1.17.1/release.yaml
kubectl apply -f https://raw.githubusercontent.com/tektoncd/catalog/main/task/git-clone/0.9/git-clone.yaml
kubectl apply -f https://raw.githubusercontent.com/tektoncd/catalog/main/task/buildah/0.9/buildah.yaml

kubectl create secret docker-registry dockerhub-credentials \
  --docker-server=https://index.docker.io/v1/ \
  --docker-username=cyprich --docker-password=<docker-hub-token>
kubectl create secret generic mongodb-credentials --from-literal=password=<heslo>

kubectl apply -f tekton/01-rbac.yaml -f tekton/02-pipeline.yaml
```

Spustenie pipeline - vytvorit a pushnut git tag, zmenit `git-tag` v [03-pipelinerun.yaml](./tekton/03-pipelinerun.yaml) a spustit:  

```bash
git tag v1.0.2
git push origin v1.0.2

kubectl create -f tekton/03-pipelinerun.yaml
tkn pipelinerun logs -f --last
```

PipelineRun pouziva `generateName` (kazde spustenie dostane nove meno), preto sa vytvara cez `kubectl create`, nie `kubectl apply`  
Pipeline klonuje kod z GitHubu, zmeny aj tag preto musia byt pred spustenim pushnute  

### 3.5 Overenie

Pipeline som spustil s verziou `1.0.1` (este pred pridanim `get-version`, verzia sa zadavala rucne):  

- vsetky 4 tasky skoncili uspesne (cca 1.5 minuty)
- na Docker Hube pribudli images `cyprich/onpk-frontend:1.0.1` a `cyprich/onpk-backend:1.0.1`
- v klastri bezia pody s images `1.0.1`
- v paticke aplikacie sa zobrazuje verzia `1.0.1` pre frontend aj backend, backend je pripojeny k databaze

### 3.6 Semanticka verzia z git tagu

Verzia sa nezadava rucne, ale zistuje sa z git tagu, takze vzdy zodpoveda konkretnemu commitu v gite  

- PipelineRun dostane iba nazov tagu, napr. `v1.0.2`
- `fetch-source` stiahne commit, na ktory tag ukazuje, aj samotny tag (parameter `refspec`, bez neho by `git-clone` tag lokalne nevytvoril)
- `get-version` cez `git describe --tags --exact-match` zisti tag naklonovaneho commitu, skontroluje format `vMAJOR.MINOR.PATCH` a odstrani `v`
- vysledok (`1.0.2`) odovzda dalsim taskom ako Tekton result `$(tasks.get-version.results.version)`

Ak tag neexistuje alebo nie je v spravnom formate, pipeline skonci chybou este pred buildom:  

|`git-tag`|vysledok|
|-|-|
|`v1.0.2`|verzia `1.0.2`|
|`main` (vetva)|chyba v `fetch-source`, tag neexistuje|
|`v9.9.9` (neexistujuci tag)|chyba v `fetch-source`|
|`1.0.2`, `v1.0`, `v1.0.2-beta`|chyba v `get-version`, nespravny format|
