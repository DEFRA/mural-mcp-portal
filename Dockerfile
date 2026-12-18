ARG PORT=3000
ARG PORT_DEBUG=9229

# Shared base stage. Base images are declared literally in FROM (not via ARG)
# so Dependabot can see and update them.
FROM defradigital/node-development:3.2.12-node24.23.0 AS base
LABEL uk.gov.defra.ffc.parent-image=defradigital/node-development:3.2.12-node24.23.0

ENV TZ="Europe/London"

COPY --chown=node:node --chmod=755 package*.json ./
RUN npm install --ignore-scripts
COPY --chown=node:node --chmod=755 . .

FROM base AS development

ARG PORT
ARG PORT_DEBUG
ENV PORT=${PORT}
EXPOSE ${PORT} ${PORT_DEBUG}

RUN npm run build

CMD [ "npm", "run", "start:dev" ]

FROM base AS production_build

ENV NODE_ENV=production

RUN npm run build

FROM defradigital/node:3.2.12-node24.23.0 AS production
LABEL uk.gov.defra.ffc.parent-image=defradigital/node:3.2.12-node24.23.0

ENV TZ="Europe/London"

# Add curl to template.
# CDP PLATFORM HEALTHCHECK REQUIREMENT
USER root
RUN apk add --no-cache curl
USER node

COPY --from=production_build /home/node/package*.json ./
COPY --from=production_build /home/node/src ./src/
COPY --from=production_build /home/node/.public/ ./.public/

RUN npm ci --omit=dev

ARG PORT
ENV PORT=${PORT}
EXPOSE ${PORT}

CMD [ "node", "src" ]
