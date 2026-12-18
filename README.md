# ONPK – semestrálna práca 2026/27

Autor: <MENO PRIEZVISKO>  
Predmet: Orchestracne nastroje pre kontajnery (ONPK), FRI UNIZA  

Riesenie nasadzuje aplikaciu TaskList (frontend, backend, MongoDB) do Kubernetes klastra v AWS:  
zabalenie do Docker images, Helm charty, CI/CD pipeline v Tektone a infrastruktura v Terraforme  

|co|kde|
|-|-|
|repozitar|[github.com/cyprich/ONPK-semestralka](https://github.com/cyprich/ONPK-semestralka)|
|Docker images|[cyprich/onpk-frontend](https://hub.docker.com/r/cyprich/onpk-frontend), [cyprich/onpk-backend](https://hub.docker.com/r/cyprich/onpk-backend)|
|zdrojove kody aplikacie|[app/](./app) (prevzate z [plectrum-engineering/fri-uniza-onpk](https://github.com/plectrum-engineering/fri-uniza-onpk), bez uprav)|
|Helm charty|[charts/](./charts)|
|CI/CD|[tekton/](./tekton)|
|infrastruktura|[terraform/](./terraform)|
|navod na spustenie od nuly|[RUNBOOK.md](./RUNBOOK.md)|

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

- Deployment s nastavitelnym poctom replik (`replicaCount`, default `2` - vysoka dostupnost, vid 2.8)
- Service typu `ClusterIP`, backend nie je dostupny zvonku klastra
- `MONGO_URL` obsahuje heslo, preto je ulozeny v Secrete a do kontajnera sa nacitava cez `secretKeyRef`
    - hodnota sa zadava iba pri instalacii cez `--set mongoUrl=...`, nie je v gite ani v ConfigMap-e
- `INSTANCE_NAME` sa nastavuje na nazov podu cez `fieldRef: metadata.name`, v paticke je tak vidno, ktora instancia odpovedala

### 2.4 Frontend

- Deployment s nastavitelnym poctom replik (`replicaCount`, default `2` - vysoka dostupnost, vid 2.8)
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

### 2.8 Vysoka dostupnost

Backend aj frontend bezia predvolene v 2 replikach (`replicaCount: 2`):  

- ak jeden pod spadne alebo sa restartuje (napr. po zlyhani liveness probe), poziadavky obsluzi druhy
- readiness probe zabezpeci, ze Service posiela poziadavky iba na pody, ktore odpovedaju
- pri nasadeni novej verzie (rolling update) bezi vzdy aspon jedna replika, aplikacia nema vypadok

MongoDB bezi v 1 replike, s `emptyDir` by kazda replika mala vlastne data (v produkcii by to bol StatefulSet s replikaciou alebo spravovana databaza)  
Cele riesenie bezi na jednom uzle (minikube), vypadok celeho uzla teda HA nepokryva  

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

Prvy beh pipeline som spustil s verziou `1.0.1` (este pred pridanim `get-version`, verzia sa zadavala rucne)  
Overenie, ze pipeline naozaj nasadi novu verziu, som spravil s git tagom `v1.0.2`:  

1. pred nasadenim bola v paticke verzia `1.0.1` pre frontend aj backend
2. vytvoril a pushol som tag `v1.0.2` a spustil pipeline
3. `get-version` zistil z tagu verziu `1.0.2`, vsetkych 5 taskov skoncilo uspesne (cca 1.5 minuty)
4. na Docker Hube pribudli images `cyprich/onpk-frontend:1.0.2` a `cyprich/onpk-backend:1.0.2`
5. po dobehnuti pipeline je v paticke `1.0.2` pre frontend aj backend, backend je pripojeny k databaze

Pocas nasadzovania som kazdu sekundu volal aplikaciu a zaznamenaval verziu a instanciu z paticky:  

|cas|frontend|backend|
|-|-|-|
|13:21:33|`1.0.1` (stary pod)|`1.0.1` (stary pod)|
|13:22:41|`1.0.2` (novy pod)|`1.0.1` (stary pod)|
|13:22:42|`1.0.2` (novy pod)|`1.0.2` (novy pod)|

Pocas rolling update chvilu odpovedali stare aj nove pody, ziadna z 88 poziadaviek pocas nasadzovania nezlyhala  
Kubernetes vypol stary pod az ked novy presiel readiness probe  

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

## 4. Cloud (AWS)

Zvolil som zakladnu cestu - jedna EC2 instancia s minikube  
Infrastruktura je popisana v Terraforme (pouzivam OpenTofu, kod je kompatibilny s oboma) v priecinku [terraform/](./terraform)  

### 4.1 Struktura

Terraform je rozdeleny do modulov a samostatnych prostredi (vid 4.8):  

```
terraform/
├── modules/
│   ├── network/        # VPC, verejny subnet, Internet Gateway
│   └── minikube/       # Security Group, SSH kluc, heslo, EC2 instancia, user_data
└── environments/
    ├── dev/            # prostredie dev, vlastny state
    └── prod/           # prostredie prod, vlastny state
```

|subor|obsah|
|-|-|
|`modules/*/main.tf`|zdroje modulu|
|`modules/*/variables.tf`|vstupy modulu|
|`modules/*/outputs.tf`|vystupy modulu (napr. ID subnetu, verejna IP)|
|[user_data.sh.tftpl](./terraform/modules/minikube/user_data.sh.tftpl)|skript, ktory sa spusti pri prvom starte instancie|
|`environments/*/main.tf`|AWS provider, zistenie mojej IP a volanie modulov s hodnotami pre dane prostredie|
|`environments/*/variables.tf`|AWS kluce, region, verzia aplikacie|
|`environments/*/outputs.tf`|verejna IP, URL aplikacie, SSH prikaz|
|`environments/*/terraform.tfvars.example`|vzor pre AWS prihlasovacie udaje|

### 4.2 Infrastruktura

```
internet -> Internet Gateway -> VPC 10.0.0.0/16
                                  public subnet 10.0.1.0/24
                                    EC2 (Ubuntu 24.04, minikube)
                                      Security Group: 22 a 30080 iba z mojej IP
```

- VPC som vytvoril cez oficialny modul [terraform-aws-modules/vpc](https://registry.terraform.io/modules/terraform-aws-modules/vpc/aws) - VPC, jeden verejny subnet, Internet Gateway a route table, bez NAT Gateway (nie je potrebna a je spoplatnena)
- Security Group povoluje iba SSH (`22`) a port aplikacie (`30080`), oba iba z mojej verejnej IP adresy
    - IP adresu zistuje Terraform automaticky (`checkip.amazonaws.com`), netreba ju nikde zadavat
- SSH kluc sa nahra z `~/.ssh/id_ed25519.pub`
- AMI je najnovsi Ubuntu 24.04 od Canonicalu (data source `aws_ami`)
- disk ma 20 GB, predvolenych 8 GB na images minikube a aplikacie nestaci

### 4.3 Typ instancie a region

Zadanie odporuca `t3.medium` vo Frankfurte (`eu-central-1`), moj AWS ucet ma ale obmedzenia:  

- ucet je na AWS Free plane a povoluje iba Free Tier typy instancii, `t3.medium` medzi ne nepatri
    - z Free Tier typov vyhovuju minikube (2 vCPU, 4 GB RAM) iba `c7i-flex.large` (4 GB) a `m7i-flex.large` (8 GB)
    - v `dev` pouzivam `c7i-flex.large` (staci na vyvoj), v `prod` `m7i-flex.large` (viac pamate), oba su v ramci Free Tier
- organizacia, do ktorej ucet patri, povoluje (cez Service Control Policy) iba region `eu-north-1` (Stockholm)
    - default v `variables.tf` je `eu-central-1` podla zadania, region prepisujem v `terraform.tfvars`

### 4.4 Instalacia cez user_data

Instancia je po `tofu apply` pripravena bez jedineho rucneho zasahu, vsetko spravi skript [user_data.sh.tftpl](./terraform/modules/minikube/user_data.sh.tftpl) pri prvom starte:  

1. nainstaluje Docker, kubectl, minikube a Helm
2. spusti minikube (pod pouzivatelom `ubuntu`, s docker driverom nesmie bezat pod rootom)
3. naklonuje tento repozitar
4. nasadi `mongodb`, `backend` a `frontend` rovnakymi Helm chartmi ako lokalne

Subor je Terraform template - Terraform v nom cez funkciu `templatefile()` nahradi `${...}` (port, verzia, heslo) skutocnymi hodnotami  
Heslo do MongoDB generuje Terraform (`random_password`), netreba ho nikde zadavat  

Aby bola aplikacia dostupna zvonku, musia platit 3 veci naraz:  

- frontend Service je typu `NodePort` s pevnym portom `30080` - v charte iba cez `--set service.type=NodePort --set service.nodePort=30080`, sablony sa nemenia
- Security Group ma otvoreny port `30080`
- minikube s docker driverom bezi vo vlastnom kontajneri, port `30080` preto vystavujem na rozhranie instancie cez `minikube start --ports=30080:30080`

### 4.5 Spustenie

```bash
cd terraform/environments/dev                   # alebo prod
cp terraform.tfvars.example terraform.tfvars   # doplnit AWS kluce (a region)

tofu init
tofu apply
```

Po cca 4 minutach je aplikacia dostupna na adrese z outputu `app_url`  
Priebeh instalacie sa da sledovat cez `ssh ubuntu@<ip> tail -f /var/log/cloud-init-output.log`  

Po skonceni treba vsetko zmazat:  

```bash
tofu destroy
```

### 4.6 Bezpecnost

- `terraform.tfvars` (AWS kluce) a Terraform state (obsahuje heslo do MongoDB) nie su v gite, vid [.gitignore](./terraform/.gitignore)
- heslo je viditelne v `user_data` instancie pre kazdeho, kto ma pristup do AWS uctu - pre tuto pracu to povazujem za prijatelne, v produkcii by som pouzil napr. AWS Secrets Manager

### 4.7 Overenie

- `tofu apply` vytvoril 13 zdrojov, instalacia na instancii trvala cca 4 minuty
- vsetky 3 pody bezia, z mojho PC cez verejnu IP: frontend aj backend vo verzii `1.0.1`, backend pripojeny k databaze, pridanie a vymazanie ulohy funguje
- ine porty instancie (napr. `8443` API servera minikube) zvonku dostupne nie su

### 4.8 Moduly a prostredia

Povodne bol cely Terraform v jednom priecinku, rozdelil som ho na 2 moduly a 2 prostredia  

Moduly ([terraform/modules/](./terraform/modules)) su znovupouzitelne casti, ktore nevedia nic o konkretnom prostredi, vsetko dostanu cez premenne:  

- `network` - VPC, verejny subnet a Internet Gateway (vnutri pouziva oficialny VPC modul)
- `minikube` - Security Group, SSH kluc, heslo do MongoDB a EC2 instancia s `user_data`

Prostredia ([terraform/environments/](./terraform/environments)) su samostatne priecinky, ktore volaju moduly s vlastnymi hodnotami  
Kazde prostredie ma vlastny `terraform.tfvars` a hlavne vlastny Terraform state, takze `tofu destroy` v `dev` nemoze zmazat nic v `prod`  
Obe prostredia mozu bezat naraz, nazvy zdrojov sa nebiju (prefix `onpk-dev` / `onpk-prod`)  

|nastavenie|dev|prod|
|-|-|-|
|prefix nazvov|`onpk-dev`|`onpk-prod`|
|VPC|`10.0.0.0/16`|`10.1.0.0/16`|
|subnet|`10.0.1.0/24`|`10.1.1.0/24`|
|typ instancie|`c7i-flex.large` (4 GB RAM)|`m7i-flex.large` (8 GB RAM)|
|tag `Environment`|`dev`|`prod`|

Vsetky zdroje dostanu cez `default_tags` providera tagy `Project = onpk` a `Environment = dev/prod`, v AWS konzole je tak hned vidno, kam patria  
Obe prostredia som overil cez `tofu validate` a `tofu plan` (kazde 13 zdrojov s hodnotami podla tabulky)  
Prostredie `dev` som aj nasadil (`tofu apply -var app_version=1.0.2`):  

- vytvorilo sa 13 zdrojov, instancia `c7i-flex.large` s tagmi `Project = onpk` a `Environment = dev`
- po cca 4 minutach bezali vsetky 3 pody, aplikacia bola z mojho PC dostupna vo verzii `1.0.2`, backend pripojeny k databaze, pridanie a vymazanie ulohy fungovalo
- `tofu destroy` zmazal vsetkych 13 zdrojov, v AWS nezostala ziadna instancia, VPC ani Elastic IP
