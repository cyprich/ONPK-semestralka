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

Pridal som [.dockerignore](./frontend/.dockerignore), kde som vypisal najbeznejsie subory a priecinky, ktore nie je potrebne kopirovat do docker image  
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
