#!/bin/bash
# Puts Ark's mailbox live on Dingo's Cloudflare. In Claude's cloud the saved key is added on the way.
# Never delete the Worker: the letters go with it (the devices would fill a new one again, docs/SYNC.md).
cd "$(dirname "$0")" && export CLOUDFLARE_API_TOKEN=${CLOUDFLARE_API_TOKEN:-proxy-injected} WRANGLER_SEND_METRICS=false
CLOUDFLARE_ACCOUNT_ID=${CLOUDFLARE_ACCOUNT_ID:-$(curl -s -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" https://api.cloudflare.com/client/v4/accounts | node -pe 'JSON.parse(require("fs").readFileSync(0)).result[0].id')}
export CLOUDFLARE_ACCOUNT_ID; exec npx --yes wrangler@4 deploy
