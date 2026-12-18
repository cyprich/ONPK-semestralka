FROM node:20-alpine

# productoin environment
ENV NODE_ENV=production

WORKDIR /app

# najprv iba node install (packages ostanu cached)
# vynechame dev zavislosti, vypnutie auditu a fundingu, vymazanie nepotrebneho cache
COPY package*.json ./
RUN npm install --omit=dev --no-audit --no-fund && npm cache clean --force

# copy vsetko ostatne
COPY . .

# aby sme nebezali pod rootom
USER node

# expose portu
EXPOSE 3000

# spustenie cez node
CMD ["node", "server.js"]
