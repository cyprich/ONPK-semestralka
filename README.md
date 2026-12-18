# ONPK – semestrálna práca

Semestralna praca z predmetu *Orchestracne nastroje pre kontajnery*, rok 2026/2027   
Autor: Peter Cyprich  

Tabulka s odkazmi pre jednoduchsiu navigaciu: 

|co|kde|
|-|-|
|repozitar|[github.com/cyprich/ONPK-semestralka](https://github.com/cyprich/ONPK-semestralka)|
|Docker images (Docker Hub)|[cyprich/onpk-frontend](https://hub.docker.com/r/cyprich/onpk-frontend), [cyprich/onpk-backend](https://hub.docker.com/r/cyprich/onpk-backend)|
|1. Kontajnerizacia|[app/](./app) (clone repozitara [plectrum-engineering/fri-uniza-onpk](https://github.com/plectrum-engineering/fri-uniza-onpk) + Dockerfiles)|
|2. Helm charty|[charts/](./charts)|
|3. CI/CD|[tekton/](./tekton)|
|4. Infrastruktura|[terraform/](./terraform)|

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

Pridal som [.dockerignore](./app/frontend/.dockerignore) (rovnaky pre frontend aj backend), kde som vypisal najbeznejsie subory a priecinky, ktore nie je potrebne kopirovat do docker image  
Su to napr. `node_modules`, `Dockerfile`, `.git`, `README.md` a subory s premennymi prostredia  
Vysledny image je tak mensi, a nedostanu sa tam subory s premennymi prostredia, ktore by mohli predstavovat bezpecnostne riziko  

Porovnaval som velkost image pred pridanim `.dockerignore` a po jeho pridani  
Velkost sa zmensila o 5 MB (frontend) a 16 MB (backend), co nie je vela, ale myslim si ze je to kvoli tomu ze aplikacia nema vela dependencies (pri vacsej aplikacii by bol rozdiel vyraznejsi)  
Konkretne velkosti su uvedene v tabulke nizsie 

|image|bez `.dockerignore`|s `.dockerignore`|
|-|-|-|
|frontend|204 MB|199 MB|
|backend|226 MB|210 MB|

### 1.3 Build, Tag, Push

Nasledne som vytvoril tags a build pre jednotlive images a nahral som ich na Docker Hub  
Pre tagy som pouzil semanticke verziovanie, a teda oznacenie verziou `1.0.0`  

Vysledne images: 
- [`cyprich/onpk-frontend:1.0.0`](https://hub.docker.com/r/cyprich/onpk-frontend)
- [`cyprich/onpk-backend:1.0.0`](https://hub.docker.com/r/cyprich/onpk-backend)

## 2. Helm

Vytvoril som 3 samostatne Helm charty v priecinku [charts/](./charts), a teda [mongodb](./charts/mongodb), [backend](./charts/backend) a [frontend](./charts/frontend)  

Vsetky charty maju rovnaku strukturu:  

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

Nazvy objektov su odvodene od nazvu release, preto charty instalujem ako `mongodb`, `backend` a `frontend`  

### 2.1 MongoDB

- Deployment s oficialnym image `mongo:7`, vzdy 1 replika (s `emptyDir` by kazda replika mala vlastne data)
- Data su v `emptyDir`, takze sa pri restarte podu stratia
- Service typu `ClusterIP` na porte `27017`
- Secret s menom a heslom, ktory si chart vytvori sam
    - heslo nie je vo `values.yaml`, zadava sa pri instalacii cez `--set auth.password=...`
    - bez hesla instalacia zlyha (funkcia `required`)
    - heslo sa negeneruje nahodne, pretoze pri `helm upgrade` by sa vygenerovalo nove a backend by sa uz nepripojil

### 2.2 Backend

- Deployment s nastavitelnym poctom replik (default `replicaCount: 2`)
- Service typu `ClusterIP`, backend nie je dostupny zvonku klastra
- `MONGO_URL` obsahuje heslo, preto je ulozeny v Secrete a do kontajnera sa nacitava cez `secretKeyRef`
    - hodnota sa zadava iba pri instalacii cez `--set mongoUrl=...`, nie je v gite ani v ConfigMape
- `INSTANCE_NAME` sa nastavuje na nazov podu cez `fieldRef: metadata.name`, v paticke stranky je tak vidno, ktora instancia odpovedala

### 2.3 Frontend

- Deployment s nastavitelnym poctom replik (default `replicaCount: 2`)
- Typ Service je hodnota `service.type` vo `values.yaml` (default `NodePort`), takze pri pripadnom nasadeni do EKS staci zmenit jednu hodnotu, nie sablonu  
- Volitelne sa da nastavit pevny port cez `service.nodePort`, aby sa dal vopred povolit v Security Group na EC2
- `BACKEND_URL` je nazov Service backendu (`http://backend:8080`)
- `APP_VERSION` sa nastavuje z hodnoty `appVersion`, ak je prazdna, pouzije sa tag image (aby sa verzia v paticke a tag image nerozisli)

### 2.4 Resources a probes

Vsetky kontajnery maju nastavene `resources.requests` a `resources.limits`   

Tiez som pridal liveness a readiness probes:

|chart|readiness|liveness|
|-|-|-|
|mongodb|`tcpSocket` na `27017`|`mongosh` prikaz `ping`|
|backend|`/healthz`|`/healthz`|
|frontend|`/healthz`|`/healthz`|

### 2.5 Spustenie 

Spustenie

```bash
minikube start

helm install mongodb charts/mongodb --set auth.password=<heslo>
helm install backend charts/backend --set mongoUrl="mongodb://root:<heslo>@mongodb:27017/?authSource=admin"
helm install frontend charts/frontend

minikube service frontend
```

### 2.6 Overenie

- V aplikacii sa da pridat uloha, oznacit ju ako splnenu a vymazat ju, stavovy riadok hlasi pripojenie
- Po zvyseni poctu replik backendu sa v paticke meni nazov instancie:

```bash
helm upgrade backend charts/backend --reuse-values --set replicaCount=3
```

## 3. CI/CD

Pre CI/CD som pouzil Tekton a Buildah, podobne ako na cviceniach  
Vsetky definicie su v priecinku [tekton/](./tekton)  

### 3.1 Struktura

|subor|obsah|
|-|-|
|[01-rbac.yaml](./tekton/01-rbac.yaml)|ServiceAccount `pipeline-sa`, Role a RoleBinding|
|[02-pipeline.yaml](./tekton/02-pipeline.yaml)|samotna pipeline `onpk-pipeline`|
|[03-pipelinerun.yaml](./tekton/03-pipelinerun.yaml)|spustenie pipeline pre konkretny git tag|

Okrem toho pipeline pouziva 2 tasky z Tekton katalogu: `git-clone` a `buildah`   

### 3.2 Pipeline

```
fetch-source -> get-version -> build-backend  -> deploy
                            -> build-frontend ->
```

- `fetch-source` - naklonuje tento repozitar z GitHubu pre dany git tag do zdielaneho workspace 
- `get-version` - zisti verziu z git tagu (popisane v bode 3.6)
- `build-backend`, `build-frontend` - Buildah zostavi image podla Dockerfile a pushne ho na Docker Hub, oba bezia paralelne
- `deploy` - nasadi `mongodb`, `backend` a `frontend` cez `helm upgrade --install` s chartmi z [charts/](./charts), spusti sa az ked su oba images na Docker Hube

Pipeline ma jeden povinny parameter `git-tag` (napr. `v1.0.2`), z ktoreho sa zisti verzia (`1.0.2`)  
Verzia sa pouzije ako tag oboch images aj ako `APP_VERSION`  
Do Helmu sa odovzdava cez `--set image.tag=...` a `--set appVersion=...`  

### 3.3 Prihlasovacie udaje a prava

Citlive udaje su ulozene iba v Kubernetes Secrets (nie v gite) a vytvaraju sa rucne pred prvym spustenim:  

- `dockerhub-credentials` - Docker Hub access token 
    - je pripojeny k ServiceAccountu `pipeline-sa`, Tekton ho v kazdom kroku zapise do `~/.docker/config.json`, odkial ho Buildah precita pri pushnuti
    - pre pipeline som vytvoril samostatny token, aby sa dal v pripade potreby zrusit bez vplyvu na ine pouzitie
- `mongodb-credentials` - heslo do MongoDB
    - `deploy` krok ho nacita do premennej prostredia cez `secretKeyRef` a odovzda ho chartom `mongodb` (`auth.password`) a `backend` (`mongoUrl`)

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
3. `get-version` zistil z tagu verziu `1.0.2`, vsetkych 5 taskov skoncilo uspesne 
4. na Docker Hube pribudli images `cyprich/onpk-frontend:1.0.2` a `cyprich/onpk-backend:1.0.2`
5. po dobehnuti pipeline je v paticke `1.0.2` pre frontend aj backend, backend je pripojeny k databaze

Zmena verzie v paticke sa prejavila az po par sekundach  
Chvilu odpovedali stare aj nove pody, ale ziadna z poziadaviek pocas nasadzovania nezlyhala  

### 3.6 Semanticka verzia z git tagu

Verzia sa nezadava rucne, ale zistuje sa z git tagu, takze vzdy zodpoveda konkretnemu commitu v gite  

- PipelineRun dostane iba nazov tagu, napr. `v1.0.2`
- `fetch-source` stiahne commit, na ktory tag ukazuje, aj samotny tag (parameter `refspec`, bez neho by `git-clone` tag lokalne nevytvoril)
- `get-version` cez `git describe --tags --exact-match` zisti tag naklonovaneho commitu, skontroluje format `vMAJOR.MINOR.PATCH` a odstrani `v`
- vysledok (`1.0.2`) odovzda dalsim taskom ako Tekton result `$(tasks.get-version.results.version)`

Ak tag neexistuje alebo nie je v spravnom formate, pipeline skonci chybou este pred buildom:  

## 4. Terraform a Cloud 

Infrastruktura je popisana v priecinku [terraform/](./terraform)  
Zvolil som zakladnu cestu - jedna EC2 instancia na Amazon AWS s minikube  

Na samotnu pracu s Amazon AWS som pouzival oficialneho providera `hashicorp/aws`  
Tiez som pouzil `hashicorp/http` (zistovanie verejnej IP adresy, vid bod 4.2) a `hashicorp/random` (vytvaranie hesla pre MongoDB)

### 4.1 Struktura priecinku

Terraform je rozdeleny do modulov a samostatnych prostredi (vid bod 4.8):  

```text
terraform/
├── modules/
│   ├── network/  # VPC, verejny subnet, Internet Gateway
│   └── minikube/  # Security Group, SSH kluc, heslo, EC2 instancia, user_data
└── environments/
    ├── dev/
    └── prod/
```

### 4.2 Infrastruktura

```text
internet -> Internet Gateway -> VPC 10.0.0.0/16
                                public subnet 10.0.1.0/24
                                EC2 (Ubuntu 24.04, minikube)
                                Security Group: 22 a 30080 iba z mojej IP
```

- VPC som vytvoril cez oficialny modul [terraform-aws-modules/vpc](https://registry.terraform.io/modules/terraform-aws-modules/vpc/aws) - VPC, jeden verejny subnet, Internet Gateway a route table  
- Security Group povoluje iba SSH a port aplikacie (`30080`), oba iba z mojej verejnej IP adresy
    - IP adresu zistuje Terraform automaticky (provider `hashicorp/http` a url `checkip.amazonaws.com`), netreba ju nikde zadavat
- SSH kluc sa nahra z `~/.ssh/id_ed25519.pub`
- OS Image je najnovsi Ubuntu 24.04 od Canonicalu (data source `aws_ami`)

### 4.3 Typ instancie a region

V zadani sa odporuca `t3.medium` v regione`eu-central-1`  

S mojim Free Tier uctom som ale musel zvolit region `eu-north-1`  
Default vo `variables.tf` som ponechal `eu-central-1`, a prepisal som ho lokalne cez `terraform.tfvars`  

Instancie typu `t3.medium` mi tiez nesli vytvorit s Free Tierom, ako alternativu som zvolil: 
- `c7i-flex.large` pre dev prostredie (2 vCPU, 4 GB RAM)
- `m7i-flex.large` pre production prostredie (2 vCPU, 8 GB RAM)  

Tieto typy instancii mali dostatocne zdroje, aby vyhovovali poziadavkam minikube (2 CPU, 2 GB RAM)  

### 4.4 Instalacia cez user_data

Instancia je po `terraform apply` pripravena vdaka skriptu [user_data.sh.tftpl](./terraform/modules/minikube/user_data.sh.tftpl)   
Subor je Terraform template - Terraform v nom nahradi `${...}` skutocnymi hodnotami (port, verzia, heslo, ...)  

Skript po prvom starte:

1. nainstaluje Docker, kubectl, minikube a Helm
2. spusti minikube (pod pouzivatelom `ubuntu`, s docker driverom nesmie bezat pod rootom)
3. naklonuje tento repozitar
4. nasadi `mongodb`, `backend` a `frontend` rovnakymi Helm chartmi ako lokalne

Heslo do MongoDB generuje Terraform (`random_password`), netreba ho nikde zadavat  

Aby bola aplikacia dostupna zvonku, museli platit 3 veci naraz:  

- frontend Service je typu `NodePort` s pevnym portom `30080` - v charte iba cez `--set service.type=NodePort --set service.nodePort=30080`, sablony sa nemenia
- Security Group ma otvoreny port `30080`
- minikube s docker driverom bezi vo vlastnom kontajneri, port `30080` preto vystavujem na rozhranie instancie cez `minikube start --ports=30080:30080`

### 4.5 Spustenie

Pred samotnym spustenim je potrebne doplnit credentials do suboru s premennymi  

```bash
# `cd` do priecinku s prostredim dev alebo prod
cd terraform/environments/dev  

# doplnenie AWS klucov (pripadne region)
cp terraform.tfvars.example terraform.tfvars  
vim terraform.tfvars

# spustenie
terraform init
terraform apply
```

Po 3-4 minutach je aplikacia dostupna na adrese z outputu (`app_url` vo vypise)  

Po skonceni treba vsetko zmazat  

```bash
terraform destroy
```

### 4.6 Bezpecnost

- `terraform.tfvars` (AWS kluce) a Terraform state (obsahuje heslo do MongoDB) nie su v gite vdaka [.gitignore](./terraform/.gitignore)
- heslo je viditelne v `user_data` instancie pre kazdeho, kto ma pristup do AWS uctu (dalo by sa vyriesit pomocou AWS Secrets Manager)

### 4.7 Overenie

- `terraform apply` vytvoril 13 zdrojov, provisioning a spustenie appky na instancii trvalo 3-4 minuty
- vsetky 3 pody bezia, z mojho PC cez verejnu IP: frontend aj backend vo verzii `1.0.2`, backend pripojeny k databaze, pridanie a vymazanie ulohy funguje
- ine porty instancie (napr. `8443` API servera minikube) zvonku dostupne nie su

### 4.8 Moduly a prostredia

Povodne bol cely Terraform v jednom priecinku, neskor som ho rozdelil na 2 moduly a 2 prostredia  

Moduly ([terraform/modules/](./terraform/modules)):  

- [network](./terraform/modules/network) - VPC, verejny subnet a Internet Gateway
- [minikube](./terraform/modules/minikube) - Security Group, SSH kluc, heslo do MongoDB a EC2 instancia s `user_data`
- Kazdy modul obsahuje
    - `main.tf` - zakladna definicia modulu
    - `variables.tf` - premenne
    - `outputs.tf` - vypisy po spusteni
- Modul `minikube` obsahuje aj subor [user_data.sh.tftpl](./terraform/modules/minikube/user_data.sh.tftpl), co je template bash scriptu, ktory sa spusti pri prvom starte instancie

Prostredia ([terraform/environments/](./terraform/environments)):  
- [dev](./terraform/environments/dev) - vyvojove prostredie
- [prod](./terraform/environments/prod) - produkcne prostredie
- Kazdy environment obsahuje
    - `main.tf` - zakladna definicia prostredia
    - `variables.tf` - premenne
    - `outputs.tf` - vypisy po spusteni
    - `terraform.tfvars.example` 
        - Vzor pre definovanie premennych (AWS credentials, AWS region, verzia aplikacie)
        - Subor je potrebne skopirovat do `terraform.tfvars` a nastavit hodnoty premennych
- Prostredia mozu bezat naraz, nazvy zdrojov sa nebiju (prefix `onpk-dev` alebo `onpk-prod`)

|nastavenie|dev|prod|
|-|-|-|
|prefix nazvov|`onpk-dev`|`onpk-prod`|
|VPC|`10.0.0.0/16`|`10.1.0.0/16`|
|subnet|`10.0.1.0/24`|`10.1.1.0/24`|
|typ instancie|`c7i-flex.large` (4 GB RAM)|`m7i-flex.large` (8 GB RAM)|
|tag `Environment`|`dev`|`prod`|

Vsetky zdroje dostanu cez `default_tags` providera tagy `Project = onpk` a `Environment = dev/prod`, v AWS konzole je tak hned vidno, kam patria  
Obe prostredia som pred spustenim overil cez `terraform validate` a `terraform plan`   

Prostredie `dev` som nasadil (`cd terraform/environments/dev && terraform apply -var app_version=1.0.2`):  

- po spusteni bezali vsetky 3 pody, aplikacia bola z mojho PC dostupna vo verzii `1.0.2`, backend pripojeny k databaze, pridanie a vymazanie ulohy fungovalo
- `terraform destroy` zmazal vsetky zdroje, v AWS nezostala ziadna instancia, VPC ani Elastic IP
