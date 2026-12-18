# ONPK – semestrálna práca

Semestrálna práca z predmetu *Orchestračné nástroje pre kontajnery*, rok 2026/2027   
Autor: Peter Cyprich  

Tabuľka s odkazmi pre jednoduchšiu navigáciu: 

|čo|kde|
|-|-|
|repozitár|[github.com/cyprich/ONPK-semestralka](https://github.com/cyprich/ONPK-semestralka)|
|Docker images (Docker Hub)|[cyprich/onpk-frontend](https://hub.docker.com/r/cyprich/onpk-frontend), [cyprich/onpk-backend](https://hub.docker.com/r/cyprich/onpk-backend)|
|1. Kontajnerizácia|[app/](./app) (clone repozitára [plectrum-engineering/fri-uniza-onpk](https://github.com/plectrum-engineering/fri-uniza-onpk) + Dockerfiles)|
|2. Helm charty|[charts/](./charts)|
|3. CI/CD|[tekton/](./tekton)|
|4. Infraštruktúra|[terraform/](./terraform)|

## 1. Kontajnerizácia

Ako prvé som si naklonoval GitHub repozitár [plectrum-engineering/fri-uniza-onpk](https://github.com/plectrum-engineering/fri-uniza-onpk) do priečinka [app/](./app)  

### 1.1 Dockerfile

Vytvoril som Dockerfile [pre frontend](./app/frontend/Dockerfile) a [pre backend](./app/backend/Dockerfile)  
Oba Dockerfiles sú v zásade rovnaké, líšia sa len exposed portom - ponechal som default hodnoty (`3000` pre frontend a `8080` pre backend)
- Base image `node:20-alpine` - menšia veľkosť (v porovnaní s Debianom)
- Poradie vrstiev
    - Najprv sa kopíruje `package*.json` a inštalujú závislosti
    - Až potom sa kopírujú zdrojové kódy 
    - Pri prípadnej zmene zdrojového kódu sa tak nemusia opätovne inštalovať všetky závislosti
- Produkčné prostredie a závislosti pomocou `NODE_ENV=production` a `npm install --omit=dev`
- Spúšťanie cez používateľa `node` namiesto `root`

### 1.2 Dockerignore

Pridal som [.dockerignore](./app/frontend/.dockerignore) (rovnaký pre frontend aj backend), kde som vypísal najbežnejšie súbory a priečinky, ktoré nie je potrebné kopírovať do docker image  
Sú to napr. `node_modules`, `Dockerfile`, `.git`, `README.md` a súbory s premennými prostredia  
Výsledný image je tak menší, a nedostanú sa tam súbory s premennými prostredia, ktoré by mohli predstavovať bezpečnostné riziko  

Porovnával som veľkosť image pred pridaním `.dockerignore` a po jeho pridaní  
Veľkosť sa zmenšila o 5 MB (frontend) a 16 MB (backend), čo nie je veľa, ale myslím si že, je to kvôli tomu, že aplikácia nemá veľa dependencies (pri väčšej aplikácii by bol rozdiel výraznejší)  
Konkrétne veľkosti sú uvedené v tabuľke nižšie 

|image|bez `.dockerignore`|s `.dockerignore`|
|-|-|-|
|frontend|204 MB|199 MB|
|backend|226 MB|210 MB|

### 1.3 Build, Tag, Push

Následne som vytvoril tags a build pre jednotlivé images a nahral som ich na Docker Hub  

```bash 
docker build -t cyprich/onpk-frontend:1.0.0 app/frontend
docker build -t cyprich/onpk-backene:1.0.0 app/backend

docker push cyprich/onpk-frontend:1.0.0
docker push cyprich/onpk-backend:1.0.0
```

Pre tagy som použil sémantické verziovanie, a teda označenie verziou `1.0.0`  

Výsledné images: 
- [`cyprich/onpk-frontend:1.0.0`](https://hub.docker.com/r/cyprich/onpk-frontend)
- [`cyprich/onpk-backend:1.0.0`](https://hub.docker.com/r/cyprich/onpk-backend)

### 1.4 Spustenie a overenie

Každý image som spustil a overil samostatne 

```bash
docker run --rm -d --name backend -p 8080:8080 -e APP_VERSION=1.0.0 cyprich/onpk-backend:1.0.0
docker run --rm -d --name frontend -p 3000:3000 -e APP_VERSION=1.0.0 cyprich/onpk-frontend:1.0.0
```

Overenie 
- Backend - `curl localhost:8080/api/info` - vrátilo verziu nastavenú cez `APP_VERSION` a `databaseConnected: false` (databáza zatiaľ neexistuje)
- Frontend - `http://localhost:3000` v prehliadači - stránka sa vykreslila, zobrazila verziu `1.0.0` a správu že backend nie je dostupný

Overenie používateľa som vykonal cez `docker exec backend id`, čo vrátilo `uid=1000(node)`    

## 2. Helm

Vytvoril som 3 samostatné Helm charty v priečinku [charts/](./charts), a teda [mongodb](./charts/mongodb), [backend](./charts/backend) a [frontend](./charts/frontend)  

Všetky charty majú rovnakú štruktúru:  

```txt
charts/<chart>/
├── Chart.yaml
├── values.yaml
├── README.md
└── templates/
    ├── deployment.yaml
    ├── service.yaml
    ├── secret.yaml  # iba v chartoch mongodb a backend 
    └── NOTES.txt
```

Názvy objektov sú odvodené od názvu release, preto charty inštalujem ako `mongodb`, `backend` a `frontend`  

### 2.1 MongoDB

- Deployment s oficiálnym image `mongo:7`, vždy 1 replika (s `emptyDir` by každá replika mala vlastné dáta)
- Dáta sú v `emptyDir`, takže sa pri reštarte podu stratia
- Service typu `ClusterIP` na porte `27017`
- Secret s menom a heslom, ktorý si chart vytvorí sám
    - heslo nie je vo `values.yaml`, zadáva sa pri inštalácii cez `--set auth.password=...`
    - bez hesla inštalácia zlyhá (funkcia `required`)
    - heslo sa negeneruje náhodne, pretože pri `helm upgrade` by sa vygenerovalo nové a backend by sa už nepripojil

### 2.2 Backend

- Deployment s nastaviteľným počtom replík (default `replicaCount: 2`)
- Service typu `ClusterIP`, backend nie je dostupný zvonku klastra
- `MONGO_URL` obsahuje heslo, preto je uložený v Secrete a do kontajnera sa načítava cez `secretKeyRef`
    - hodnota sa zadáva iba pri inštalácii cez `--set mongoUrl=...`, nie je v gite ani v ConfigMape
- `INSTANCE_NAME` sa nastavuje na názov podu cez `fieldRef: metadata.name`, v pätičke stránky je tak vidno, ktorá inštancia odpovedala

### 2.3 Frontend

- Deployment s nastaviteľným počtom replík (default `replicaCount: 2`)
- Typ Service je hodnota `service.type` vo `values.yaml` (default `NodePort`), takže pri prípadnom nasadení do EKS stačí zmeniť jednu hodnotu, nie šablónu  
- Voliteľne sa dá nastaviť pevný port cez `service.nodePort`, aby sa dal vopred povoliť v Security Group na EC2
- `BACKEND_URL` je názov Service backendu (`http://backend:8080`)
- `APP_VERSION` sa nastavuje z hodnoty `appVersion`, ak je prázdna, použije sa tag image (aby sa verzia v pätičke a tag image nerozišli)

### 2.4 Resources a probes

Všetky kontajnery majú nastavené `resources.requests` a `resources.limits`   

Tiež som pridal liveness a readiness probes:

|chart|readiness|liveness|
|-|-|-|
|mongodb|`tcpSocket` na `27017`|`mongosh` príkaz `ping`|
|backend|`/healthz`|`/healthz`|
|frontend|`/healthz`|`/healthz`|

### 2.5 Spustenie 

```bash
minikube start

helm install mongodb charts/mongodb --set auth.password=<heslo>
helm install backend charts/backend --set mongoUrl="mongodb://root:<heslo>@mongodb:27017/?authSource=admin"
helm install frontend charts/frontend

minikube service frontend
```

### 2.6 Overenie

- V aplikácii sa dá pridať úloha, označiť ju ako splnenú a vymazať ju, stavový riadok hlási pripojenie
- Po zvýšení počtu replík backendu sa v pätičke mení názov inštancie:

```bash
helm upgrade backend charts/backend --reuse-values --set replicaCount=3
```

## 3. CI/CD

Pre CI/CD som použil Tekton a Buildah, podobne ako na cvičeniach  
Všetky definície sú v priečinku [tekton/](./tekton)  

### 3.1 Štruktúra

|súbor|obsah|
|-|-|
|[01-rbac.yaml](./tekton/01-rbac.yaml)|ServiceAccount `pipeline-sa`, Role a RoleBinding|
|[02-pipeline.yaml](./tekton/02-pipeline.yaml)|samotná pipeline `onpk-pipeline`|
|[03-pipelinerun.yaml](./tekton/03-pipelinerun.yaml)|spustenie pipeline pre konkrétny git tag|

Okrem toho pipeline používa 2 tasky z Tekton katalógu: `git-clone` a `buildah`   

### 3.2 Pipeline

```
fetch-source -> get-version -> build-backend  -> deploy
                            -> build-frontend ->
```

- `fetch-source` - naklonuje tento repozitár z GitHubu pre daný git tag do zdieľaného workspace 
- `get-version` - zistí verziu z git tagu (popísané v bode 3.6)
- `build-backend`, `build-frontend` - Buildah zostaví image podľa Dockerfile a pushne ho na Docker Hub, oba bežia paralelne
- `deploy` - nasadí `mongodb`, `backend` a `frontend` cez `helm upgrade --install` s chartmi z [charts/](./charts), spustí sa až keď sú oba images na Docker Hube

Pipeline má jeden povinný parameter `git-tag` (napr. `v1.0.2`), z ktorého sa zistí verzia (`1.0.2`)  
Verzia sa použije ako tag oboch images aj ako `APP_VERSION`  
Do Helmu sa odovzdáva cez `--set image.tag=...` a `--set appVersion=...`  

### 3.3 Prihlasovacie údaje a práva

Citlivé údaje sú uložené iba v Kubernetes Secrets (nie v gite) a vytvárajú sa ručne pred prvým spustením:  

- `dockerhub-credentials` - Docker Hub access token 
    - je pripojený k ServiceAccountu `pipeline-sa`, Tekton ho v každom kroku zapíše do `~/.docker/config.json`, odkiaľ ho Buildah prečíta pri pushnutí
    - pre pipeline som vytvoril samostatný token, aby sa dal v prípade potreby zrušiť bez vplyvu na iné použitie
- `mongodb-credentials` - heslo do MongoDB
    - `deploy` krok ho načíta do premennej prostredia cez `secretKeyRef` a odovzdá ho chartom `mongodb` (`auth.password`) a `backend` (`mongoUrl`)

Práva má cez ServiceAccount `pipeline-sa` a Role `pipeline-deployer`, ktorá povoluje iba to, čo Helm potrebuje v namespace `default`:  

- Deployments, Services a Secrets (Helm si do Secretov ukladá aj informácie o releasoch) - vytváranie a úprava
- Pods, ReplicaSets a Events - iba čítanie (`helm --wait` sleduje, či sú nové pody pripravené)

### 3.4 Spustenie

Jednorazová príprava (Tekton, katalógové tasky, Secrety):  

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

Spustenie pipeline - vytvoriť a pushnúť git tag, zmeniť `git-tag` v [03-pipelinerun.yaml](./tekton/03-pipelinerun.yaml) a spustiť:  

```bash
git tag v1.0.2
git push origin v1.0.2

kubectl create -f tekton/03-pipelinerun.yaml
tkn pipelinerun logs -f --last
```

PipelineRun používa `generateName` (každé spustenie dostane nové meno), preto sa vytvára cez `kubectl create`, nie `kubectl apply`  
Pipeline klonuje kód z GitHubu, zmeny aj tag preto musia byť pred spustením pushnuté  

### 3.5 Overenie

Prvý beh pipeline som spustil s verziou `1.0.1` (ešte pred pridaním `get-version`, verzia sa zadávala ručne)  
Overenie, že pipeline naozaj nasadí novú verziu, som spravil s git tagom `v1.0.2`:  

1. pred nasadením bola v pätičke verzia `1.0.1` pre frontend aj backend
2. vytvoril a pushol som tag `v1.0.2` a spustil pipeline
3. `get-version` zistil z tagu verziu `1.0.2`, všetkých 5 taskov skončilo úspešne 
4. na Docker Hube pribudli images `cyprich/onpk-frontend:1.0.2` a `cyprich/onpk-backend:1.0.2`
5. po dobehnutí pipeline je v pätičke `1.0.2` pre frontend aj backend, backend je pripojený k databáze

Zmena verzie v pätičke sa prejavila až po pár sekundách  
Chvíľu odpovedali staré aj nové pody, ale žiadna z požiadaviek počas nasadzovania nezlyhala  

### 3.6 Sémantická verzia z git tagu

Verzia sa nezadáva ručne, ale zisťuje sa z git tagu, takže vždy zodpovedá konkrétnemu commitu v gite  

- PipelineRun dostane iba názov tagu, napr. `v1.0.2`
- `fetch-source` stiahne commit, na ktorý tag ukazuje, aj samotný tag (parameter `refspec`, bez neho by `git-clone` tag lokálne nevytvoril)
- `get-version` cez `git describe --tags --exact-match` zistí tag naklonovaného commitu, skontroluje formát `vMAJOR.MINOR.PATCH` a odstráni `v`
- výsledok (`1.0.2`) odovzdá ďalším taskom ako Tekton result `$(tasks.get-version.results.version)`

Ak tag neexistuje alebo nie je v správnom formáte, pipeline skončí chybou ešte pred buildom  

## 4. Terraform a Cloud 

Infraštruktúra je popísaná v priečinku [terraform/](./terraform)  
Zvolil som základnú cestu - jedna EC2 inštancia na Amazon AWS s minikube  

Na samotnú prácu s Amazon AWS som používal oficiálneho providera `hashicorp/aws`  
Tiež som použil `hashicorp/http` (zisťovanie verejnej IP adresy, viď bod 4.2) a `hashicorp/random` (vytváranie hesla pre MongoDB)

### 4.1 Štruktúra priečinku

Terraform je rozdelený do modulov a samostatných prostredí (viď bod 4.8):  

```text
terraform/
├── modules/
│   ├── network/  # VPC, verejný subnet, Internet Gateway
│   └── minikube/  # Security Group, SSH kľúč, heslo, EC2 inštancia, user_data
└── environments/
    ├── dev/
    └── prod/
```

### 4.2 Infraštruktúra

```text
internet -> Internet Gateway -> VPC 10.0.0.0/16
                                public subnet 10.0.1.0/24
                                EC2 (Ubuntu 24.04, minikube)
                                Security Group: 22 a 30080 iba z mojej IP
```

- VPC som vytvoril cez oficiálny modul [terraform-aws-modules/vpc](https://registry.terraform.io/modules/terraform-aws-modules/vpc/aws) - VPC, jeden verejný subnet, Internet Gateway a route table  
- Security Group povoluje iba SSH a port aplikácie (`30080`), oba iba z mojej verejnej IP adresy
    - IP adresu zisťuje Terraform automaticky (provider `hashicorp/http` a url `checkip.amazonaws.com`), netreba ju nikde zadávať
- SSH kľúč sa nahrá z `~/.ssh/id_ed25519.pub`
- OS Image je najnovší Ubuntu 24.04 od Canonicalu (data source `aws_ami`)

### 4.3 Typ inštancie a región

V zadaní sa odporúča `t3.medium` v regióne`eu-central-1`  

S mojím Free Tier účtom som ale musel zvoliť región `eu-north-1`  
Default vo `variables.tf` som ponechal `eu-central-1`, a prepisal som ho lokálne cez `terraform.tfvars`  

Inštancie typu `t3.medium` mi tiež nešli vytvoriť s Free Tierom, ako alternatívu som zvolil: 
- `c7i-flex.large` pre dev prostredie (2 vCPU, 4 GB RAM)
- `m7i-flex.large` pre production prostredie (2 vCPU, 8 GB RAM)  

Tieto typy inštancií mali dostatočné zdroje, aby vyhovovali požiadavkám minikube (2 CPU, 2 GB RAM)  

### 4.4 Inštalácia cez user_data

Inštancia je po `terraform apply` pripravená vďaka skriptu [user_data.sh.tftpl](./terraform/modules/minikube/user_data.sh.tftpl)   
Súbor je Terraform template - Terraform v ňom nahradí `${...}` skutočnými hodnotami (port, verzia, heslo, ...)  

Skript po prvom starte:

1. nainštaluje Docker, kubectl, minikube a Helm
2. spustí minikube (pod používateľom `ubuntu`, s docker driverom nesmie bežať pod rootom)
3. naklonuje tento repozitár
4. nasadí `mongodb`, `backend` a `frontend` rovnakými Helm chartmi ako lokálne

Heslo do MongoDB generuje Terraform (`random_password`), netreba ho nikde zadávať  

Aby bola aplikácia dostupná zvonku, museli platiť 3 veci naraz:  

- frontend Service je typu `NodePort` s pevným portom `30080` - v charte iba cez `--set service.type=NodePort --set service.nodePort=30080`, šablóny sa nemenia
- Security Group má otvorený port `30080`
- minikube s docker driverom beží vo vlastnom kontajneri, port `30080` preto vystavujem na rozhranie inštancie cez `minikube start --ports=30080:30080`

### 4.5 Spustenie

Pred samotným spustením je potrebné doplniť credentials do súboru s premennými  

```bash
# `cd` do priečinku s prostredím dev alebo prod
cd terraform/environments/dev  

# doplnenie AWS kľúčov (prípadne región)
cp terraform.tfvars.example terraform.tfvars  
vim terraform.tfvars

# spustenie
terraform init
terraform apply
```

Po 3-4 minútach je aplikácia dostupná na adrese z outputu (`app_url` vo výpise)  

Po skončení treba všetko zmazať  

```bash
terraform destroy
```

### 4.6 Bezpečnosť

- `terraform.tfvars` (AWS kľúče) a Terraform state (obsahuje heslo do MongoDB) nie sú v gite vďaka [.gitignore](./terraform/.gitignore)
- heslo je viditeľné v `user_data` inštancie pre každého, kto má prístup do AWS účtu (dalo by sa vyriešiť pomocou AWS Secrets Manager)

### 4.7 Overenie

- `terraform apply` vytvoril 13 zdrojov, provisioning a spustenie appky na inštancii trvalo 3-4 minúty
- všetky 3 pody bežia, z môjho PC cez verejnú IP: frontend aj backend vo verzii `1.0.2`, backend pripojený k databáze, pridanie a vymazanie úlohy funguje
- iné porty inštancie (napr. `8443` API servera minikube) zvonku dostupné nie sú

### 4.8 Moduly a prostredia

Pôvodne bol celý Terraform v jednom priečinku, neskôr som ho rozdelil na 2 moduly a 2 prostredia  

Moduly ([terraform/modules/](./terraform/modules)):  

- [network](./terraform/modules/network) - VPC, verejný subnet a Internet Gateway
- [minikube](./terraform/modules/minikube) - Security Group, SSH kľúč, heslo do MongoDB a EC2 inštancia s `user_data`
- Každý modul obsahuje
    - `main.tf` - základná definícia modulu
    - `variables.tf` - premenné
    - `outputs.tf` - výpisy po spustení
- Modul `minikube` obsahuje aj súbor [user_data.sh.tftpl](./terraform/modules/minikube/user_data.sh.tftpl), čo je template bash scriptu, ktorý sa spustí pri prvom starte inštancie

Prostredia ([terraform/environments/](./terraform/environments)):  
- [dev](./terraform/environments/dev) - vývojové prostredie
- [prod](./terraform/environments/prod) - produkčné prostredie
- Každý environment obsahuje
    - `main.tf` - základná definícia prostredia
    - `variables.tf` - premenné
    - `outputs.tf` - výpisy po spustení
    - `terraform.tfvars.example` 
        - Vzor pre definovanie premenných (AWS credentials, AWS región, verzia aplikácie)
        - Súbor je potrebné skopírovať do `terraform.tfvars` a nastaviť hodnoty premenných
- Prostredia môžu bežať naraz, názvy zdrojov sa nebijú (prefix `onpk-dev` alebo `onpk-prod`)

|nastavenie|dev|prod|
|-|-|-|
|prefix názvov|`onpk-dev`|`onpk-prod`|
|VPC|`10.0.0.0/16`|`10.1.0.0/16`|
|subnet|`10.0.1.0/24`|`10.1.1.0/24`|
|typ inštancie|`c7i-flex.large` (4 GB RAM)|`m7i-flex.large` (8 GB RAM)|
|tag `Environment`|`dev`|`prod`|

Všetky zdroje dostanú cez `default_tags` providera tagy `Project = onpk` a `Environment = dev/prod`, v AWS konzole je tak hneď vidno, kam patria  
Obe prostredia som pred spustením overil cez `terraform validate` a `terraform plan`   

Prostredie `dev` som nasadil (`cd terraform/environments/dev && terraform apply -var app_version=1.0.2`):  

- po spustení bežali všetky 3 pody, aplikácia bola z môjho PC dostupná vo verzii `1.0.2`, backend pripojený k databáze, pridanie a vymazanie úlohy fungovalo
- `terraform destroy` zmazal všetky zdroje, v AWS nezostala žiadna inštancia, VPC ani Elastic IP
