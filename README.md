# Workshop: Fra tomt repo til egen server med CI/CD

Etter workshopen har du:

- en egen Hetzner-server med Coolify, klargjort for deg før workshopen
- en firewall definert som kode med OpenTofu
- ditt eget domene, der DNS styres av Tofu
- en app som deployes automatisk når du pusher til GitHub

```
git push → GitHub → (Actions: test) → Coolify-webhook → Coolify bygger Dockerfile → deploy
                                                │
              Tofu oppretter: firewall, DNS-sone + records (rundt serveren din)
                                                │
           Traefik (i Coolify) ruter app.<domene> + henter Let's Encrypt-sertifikat
```

**Hvem eier hva?**

| | Eies av | Hva |
|---|---|---|
| DNS | Tofu | Sonen, A/AAAA for `@` (selve domenet) og wildcard `*`, alle til serverens IP |
| Ruting og TLS | Coolify | Domenet settes på appen i Coolify. Nye apper trenger ingen DNS-endring, fordi wildcarden allerede peker riktig |

Stegene under følger samme rekkefølge som presentasjonen. Henger du etter? Hvert steg har en branch
(`checkpoint-1` … `checkpoint-7`) som viser repoet slik det skal se ut når steget er ferdig:

```sh
git diff checkpoint-4 -- infra/     # sammenlign det du har med fasiten
git checkout checkpoint-4 -- infra/ # eller hent fasiten for en mappe
```

> **Kommandoer:** Eksemplene er skrevet for bash/zsh. På Windows fungerer de i Git Bash eller WSL.

---

## Sikkerhet og fallgruver – les dette først

- **Commit aldri `terraform.tfvars` eller state.** Begge inneholder API-tokenet ditt. Sjekk at `.gitignore` dekker dem før første commit (`git status` skal aldri vise dem).
- **Den første som registrerer seg i Coolify blir admin.** Dashboardet ligger åpent på internett fra det øyeblikket du kjører `tofu apply` i steg 4. Registrer deg med en gang.
- **Hold SSH åpen bare for din egen IP,** og steng 8000/6001/6002 så snart dashboardet ligger på domene (steg 6).
- **Let's Encrypt feiler hvis DNS ikke peker riktig ennå.** Sjekk med `dig NS <domene>` og `dig app.<domene>` før du setter domener i Coolify. Mange mislykkede forsøk kan gi deg en midlertidig sperre.
- **Bytte av navnetjenere tar tid** (fra minutter til et døgn). Derfor gjøres det i steg 0, før workshopen.
- **Hetzner har en grense for antall servere per konto.** Arrangøren må be om økning i god tid (se under).

<details>
<summary><strong>For arrangøren: sjekkliste før workshopen</strong></summary>

- Opprett ett Hetzner Cloud-prosjekt per deltaker (f.eks. `workshop-ola`).
- Inviter hver deltaker **bare til sitt eget prosjekt**, med rollen **Admin**. Rollen Member kan ikke opprette DNS-soner. Roller og API-tokens gjelder ett prosjekt, så deltakerne kan ikke se eller endre hverandres servere og DNS. Dobbeltsjekk medlemslisten i hvert prosjekt etterpå.
- **Sett kostnadsvarsel per prosjekt:** åpne **Usage** i Hetzner Console (<https://console.hetzner.com/usage>) og klikk på beløpet for hvert prosjekt. Du får e-post når prosjektet passerer grensen den måneden. Én server koster ca. 6 EUR/mnd, så 10 EUR er en passe grense. Dette er et varsel, ikke en sperre: Hetzner har ingen måte å hindre en Admin i å opprette flere servere.
- Avtal rammene med deltakerne: én server per person, og alt utover det avklares først.
- Sjekk grensene under **Limits** i Hetzner Console (<https://console.hetzner.com/limits>). Trenger dere flere servere eller prosjekter (standard er 20 prosjekter per konto), bruk **Request change → Limit increase**. Forespørsler behandles manuelt i arbeidstiden, så gjør det noen dager før.
- Send ut steg 0 minst en uke før, og samle inn den offentlige SSH-nøkkelen fra hver deltaker.
- **Opprett serverne på forhånd** (se under). De rimelige servertypene er ofte utsolgt, så gjør det når de er ledige, ikke på workshopdagen.

**Opprette en server for en deltaker** (i Hetzner Console, i deltakerens prosjekt):

1. **Firewalls → Create Firewall:** kall den `workshop-locked` og fjern alle innkommende regler. Den holder serveren stengt til deltakeren kobler på sin egen firewall i steg 4.
2. **Security → SSH keys:** legg inn deltakerens offentlige nøkkel.
3. **Servers → Add Server:**
   - Type: **Cost-Optimized**, `cx23` eller `cax11` (2 vCPU, 4 GB, ca. 6 EUR/mnd). Er den grået ut med «Limited availability», prøv en annen lokasjon (Helsinki, Nürnberg, Falkenstein) eller et annet tidspunkt.
   - Image: Ubuntu 24.04
   - SSH key: deltakerens nøkkel
   - Firewall: `workshop-locked`
   - Cloud config: lim inn innholdet i `infra/cloud-init.yaml`
   - Name: `workshop-<navn>`, nøyaktig. Tofu finner serveren på dette navnet.
4. Gi deltakeren beskjed om hvilket `<navn>` du brukte. Det er verdien de setter som `name` i steg 3.

Coolify installerer seg selv i løpet av 3–5 minutter. Ingen når dashboardet før deltakeren åpner det, så ingen andre kan registrere seg som admin i mellomtiden.

</details>

---

## Velg spor

De fleste følger hovedsporet. Passer det ikke for deg, velger du ett av de andre før du begynner. Resten av oppskriften er lik for alle.

| Spor | For deg som | Det du gjør annerledes |
|---|---|---|
| **A: Hovedsporet** | har et domene du kan flytte til Hetzner | Ingenting. Følg stegene som de står. |
| **[B: Behold DNS der den er](#spor-b-jeg-vil-ikke-flytte-hele-domenet)** | har et domene, men vil bare bruke et subdomene | `manage_dns = false`, og to DNS-records du legger inn selv |
| **[C: Uten domene](#spor-c-jeg-har-ikke-noe-domene)** | ikke har noe domene | `domain = "<server_ip>.sslip.io"` og `manage_dns = false` |
| **[D: Lag serveren selv](#spor-d-opprett-serveren-selv)** | vil at Tofu skal opprette serveren også | `create_server = true`. Avtal med arrangøren først. |

Spor B og C handler om domenet og velges i steg 0. Spor D handler om serveren og velges i steg 4. D kan kombineres med de andre.

---

## Steg 0 – Forutsetninger (før workshopen)

Installer og sjekk:

| Verktøy | Sjekk |
|---|---|
| [OpenTofu](https://opentofu.org/docs/intro/install/) 1.8 eller nyere | `tofu version` |
| Git | `git --version` |
| Docker (valgfritt, bare til steg 2) | `docker run --rm hello-world` |
| SSH-nøkkel | `cat ~/.ssh/id_ed25519.pub` – mangler den: `ssh-keygen -t ed25519`. **Send den offentlige nøkkelen (`.pub`) til arrangøren**, som legger den inn på serveren din |
| GitHub-konto | du kan pushe til egne repoer |
| Hetzner | invitasjonen til prosjektet ditt er akseptert, og du ser prosjektet i <https://console.hetzner.com> |

### Domenet

Hovedsporet (A) krever et eget domene hos en registrar (Domeneshop, Cloudflare, Namecheap ...). Har du ikke det, eller vil du ikke flytte det, bruker du **spor B** eller **spor C** rett under.
Det eneste manuelle steget i hele workshopen er å peke domenet til Hetzners navnetjenere. Logg inn hos registraren og sett disse som navnetjenere:

```
hydrogen.ns.hetzner.com
oxygen.ns.hetzner.com
helium.ns.hetzner.de
```

Navnene er faste, så du kan gjøre dette før sonen finnes hos Hetzner. Fra byttet til steg 4 svarer ikke domenet, så bruk et domene som ikke er i bruk til noe annet.

#### Spor B: jeg vil ikke flytte hele domenet

Hetzner DNS støtter ikke soner for subdomener (f.eks. `lab.mittdomene.no`), så du kan ikke delegere bare et subdomene til Hetzner. Behold i stedet DNS der den er, og legg inn to records selv:

1. I `terraform.tfvars` (steg 3) setter du `domain = "lab.mittdomene.no"` og `manage_dns = false`. Da oppretter Tofu ingen sone.
2. Etter `tofu apply` (steg 4) legger du inn disse hos din nåværende DNS-leverandør, med IP-en fra `tofu output server_ip`:

   | Navn | Type | Verdi |
   |---|---|---|
   | `lab` | A | `<server_ip>` |
   | `*.lab` | A | `<server_ip>` |

Resten av workshopen er lik. Appen havner på `app.lab.mittdomene.no`. Du trenger ikke gjøre noe i steg 0 utover å sjekke at du har tilgang til DNS-innstillingene.

#### Spor C: jeg har ikke noe domene

Bruk [sslip.io](https://sslip.io). Det er en gratis DNS-tjeneste der adressen inneholder IP-en: `app.203.0.113.10.sslip.io` peker til `203.0.113.10` uten at du setter opp noe.

1. Finn IP-en til serveren din. Du får den av arrangøren, eller du finner den i Hetzner Console.
2. I `terraform.tfvars` (steg 3) setter du `domain = "<server_ip>.sslip.io"` og `manage_dns = false`. Da oppretter Tofu bare firewallen.
3. Hopp over navnetjenerne over. Resten av workshopen er lik, og appen havner på `app.<server_ip>.sslip.io`.

Alle som bruker sslip.io, deler på kvoten hos Let's Encrypt, så det kan hende du ikke får sertifikat. Bruk i så fall `http://` i adressene i Coolify. Du kan bytte til et eget domene senere ved å endre `domain` og kjøre `tofu apply` på nytt.

#### Sjekkpunkt for steg 0

**Du skal nå se** Hetzners navnetjenere når du spør etter domenet (gjelder spor A, i spor B og C hopper du over dette):

```sh
dig NS mittdomene.no +short
# hydrogen.ns.hetzner.com.
# oxygen.ns.hetzner.com.
# helium.ns.hetzner.de.
```

> **Feilsøking**
> - *Har ikke `dig`* (Windows): bruk `nslookup -type=NS mittdomene.no`.
> - *Ser fortsatt de gamle navnetjenerne:* vent. Spør registrarens egne servere direkte for å se om endringen er lagret: `dig NS mittdomene.no @<en av de gamle navnetjenerne>`.
> - *Registraren avviser navnetjenerne:* noen registrarer og toppdomener sjekker at navnetjenerne faktisk svarer for domenet før de godtar byttet. Da må sonen finnes først: gjør byttet rett etter steg 4.
> - *`docker run` feiler:* Docker Desktop er ikke startet.

---

## Steg 1 – Repoet

Du trenger din egen kopi på GitHub, siden Coolify skal deploye fra ditt repo.
Bruk **Use this template** (eller **Fork**) på GitHub, og klon kopien:

```sh
git clone git@github.com:<ditt-brukernavn>/<repo>.git
cd <repo>
git fetch origin 'refs/heads/checkpoint-*:refs/heads/checkpoint-*'   # hent fasit-branchene
```

Strukturen:

```
.
├── CLAUDE.md                  # Kontekst og regler for Claude
├── README.md                  # Denne oppskriften
├── .gitignore                 # *.tfvars, *.tfstate*, .terraform/, .env
├── app/
│   ├── Dockerfile             # Det Coolify bygger
│   ├── src/                   # app.ts (sidene) og server.ts (oppstart)
│   └── test/
├── infra/                     # Det du kjører med tofu
│   ├── versions.tf            # Provider og pinnet versjon
│   ├── variables.tf           # Alt du kan stille på
│   ├── main.tf                # Firewall, koblet til serveren din
│   ├── dns.tf                 # Sone og records
│   ├── server.tf              # Valgfritt: opprett serveren selv
│   ├── cloud-init.yaml        # Installerer Coolify ved første oppstart
│   ├── outputs.tf
│   └── terraform.tfvars.example
└── .github/workflows/
    └── ci.yml                 # Test og bygg på PR og push
```

**Sjekkpunkt: du skal nå se** ditt eget repo som `origin`, og at hemmeligheter er ignorert:

```sh
git remote -v                                 # peker på ditt brukernavn
git check-ignore -v infra/terraform.tfvars    # skriver ut en linje fra .gitignore
```

> **Feilsøking**
> - *`Permission denied (publickey)`:* SSH-nøkkelen er ikke lagt inn på GitHub. Bruk HTTPS-adressen, eller legg til nøkkelen under Settings → SSH keys.
> - *`origin` peker på workshop-repoet:* du klonet originalen. Lag din egen kopi og kjør `git remote set-url origin <din-adresse>`.
> - *Ingen `checkpoint-*`-brancher:* templates kopierer bare `main` med mindre du huker av «Include all branches». Hent dem fra workshop-repoet: `git fetch <workshop-repo-url> 'refs/heads/checkpoint-*:refs/heads/checkpoint-*'`.

---

## Steg 2 – Appen lokalt

Appen er en liten webserver skrevet i TypeScript, uten avhengigheter. Node 24 kjører TypeScript direkte, så det er ikke noe kompileringssteg. Den viser en tekst, commit-SHA og byggetidspunkt, slik at du ser at en push faktisk har gått ut.

```sh
docker build -t workshop-app app
docker run --rm -p 3000:3000 workshop-app
```

Åpne <http://localhost:3000>. Stopp med `Ctrl+C`.

Les `app/Dockerfile`. Det er verdt å merke seg:

- **Multi-stage:** første stage kjører testene og noterer byggetidspunktet. Andre stage er det som faktisk kjører, uten testkode. Feiler en test, feiler bygget.
- **Non-root:** `USER node` – prosessen kjører ikke som root i containeren.
- **`EXPOSE 3000`:** porten Coolify skal rute trafikk til.
- **`HEALTHCHECK`:** Docker (og dermed Coolify) spør `/health` for å vite om containeren er frisk.
- **`ARG SOURCE_COMMIT`:** Coolify sender inn commit-SHA når den bygger.

**Sjekkpunkt: du skal nå se** siden med «Hei fra workshopen!», commit `unknown` og et byggetidspunkt, og:

```sh
curl localhost:3000/health
# {"status":"ok","commit":"unknown"}
```

> **Feilsøking**
> - *`port is already allocated`:* noe annet bruker 3000. Kjør med `-p 3001:3000` og åpne port 3001.
> - *Bygget stopper på `RUN node --test`:* en test feiler. Kjør `cd app && npm test` for å se hvilken (krever Node 24, eller 22.18 og nyere).
> - *Vil se commit lokalt:* `docker build --build-arg SOURCE_COMMIT=$(git rev-parse --short HEAD) -t workshop-app app`.

---

## Steg 3 – API-token

1. Åpne prosjektet ditt i <https://console.hetzner.com>.
2. Gå til **Security → API tokens → Generate API token**.
3. Velg **Read & Write**. Tokenet vises bare én gang.
4. Lag din egen variabelfil og fyll den ut:

```sh
cd infra
cp terraform.tfvars.example terraform.tfvars
```

| Variabel | Verdi |
|---|---|
| `hcloud_token` | tokenet du nettopp laget |
| `name` | navnet arrangøren ga deg, f.eks. `ola`. Serveren din heter `workshop-<name>` |
| `domain` | domenet ditt, f.eks. `mittdomene.no` |
| `admin_cidrs` | din offentlige IP + `/32`. Finn den med `curl -4 ifconfig.me` |

**Sjekkpunkt: du skal nå se** at git ikke vet om filen:

```sh
git status --short    # terraform.tfvars skal IKKE stå i listen
```

> **Feilsøking**
> - *Finner ikke «API tokens»:* du står i feil prosjekt, eller har ikke fått riktig rolle. Spør arrangøren.
> - *`terraform.tfvars` dukker opp i `git status`:* stopp. Sjekk at `.gitignore` i roten inneholder `*.tfvars`.
> - *Har du committet eller limt tokenet et sted ved et uhell?* Slett det i Hetzner Console og lag et nytt. Det er eneste trygge løsning.

---

## Steg 4 – Provisjonering

```sh
cd infra
tofu init      # laster ned hcloud-provideren
tofu plan      # viser hva som vil skje, uten å endre noe
tofu apply     # oppretter ressursene (svar "yes")
```

Serveren din finnes allerede: arrangøren har opprettet `workshop-<name>` i prosjektet ditt, med Coolify installert. Tofu slår den opp og bygger resten rundt den.

`plan` skal vise **7 ressurser** (2 med `manage_dns = false`):

| Ressurs | Fil | Hva den er |
|---|---|---|
| `data.hcloud_server` | `main.tf` | Ikke en ny ressurs, men et oppslag: finner serveren `workshop-<name>` og IP-adressene dens |
| `hcloud_firewall` | `main.tf` | 22 bare fra `admin_cidrs`, 80/443 fra alle, 8000/6001/6002 bare når `coolify_ui_open = true` |
| `hcloud_firewall_attachment` | `main.tf` | Kobler firewallen til serveren |
| `hcloud_zone` | `dns.tf` | DNS-sonen for domenet ditt |
| `hcloud_zone_rrset` × 4 | `dns.tf` | A og AAAA for `@` og `*`, alle til serveren |

State lagres lokalt i `infra/terraform.tfstate`. Den filen *er* Tofus hukommelse: mister du den, vet ikke Tofu lenger hva den har laget.

`apply` er ferdig på under ett minutt. I det øyeblikket firewallen din kobles til, er Coolify-dashboardet åpent for hele internett. Gå videre til steg 5 **med en gang**.

### Spor D: opprett serveren selv

`infra/server.tf` viser hvordan serveren din ble laget, og kan lage en ny: SSH-nøkkel, server med Ubuntu 24.04, og `cloud-init.yaml` som installerer Coolify ved første oppstart.

Sett `create_server = true` i `terraform.tfvars`. Da oppretter Tofu serveren i stedet for å slå opp den eksisterende (8 ressurser i planen). Avtal det med arrangøren først, og slett den forhåndslagde serveren, siden to servere ikke kan hete det samme.

- Tofu velger den første ledige typen fra `server_types` (default `cx23` og `cax11`). De er ofte utsolgt. Er ingen ledige, stopper planen, og du kan prøve `location = "nbg1"` eller `"fsn1"`.
- Coolify-installasjonen tar 3–5 minutter etter `apply`. Vent på den med `ssh root@$(tofu output -raw server_ip) "cloud-init status --wait"`.

### Sjekkpunkt for steg 4

**Du skal nå se** fem outputs, at DNS peker på serveren, og Coolifys registreringsside:

```sh
tofu output                       # server_ip, server_type, coolify_url, app_url_example, nameservers
dig app.mittdomene.no +short      # samme IP som server_ip
curl -I $(tofu output -raw coolify_url)   # HTTP 200 eller 302
```

> **Feilsøking**
> - *Planen finner ikke serveren (`server not found`):* `name` må være nøyaktig det arrangøren brukte, slik at serveren heter `workshop-<name>`. Sjekk navnet under Servers i Hetzner Console, og at tokenet er fra riktig prosjekt.
> - *Feil ved oppretting av sonen (`forbidden` eller «already claimed»):* du mangler Admin-rollen, eller domenet ligger allerede i en annen Hetzner-konto.
> - *SSH henger:* IP-en din har endret seg (VPN, mobilnett). Oppdater `admin_cidrs` og kjør `tofu apply`.
> - *`REMOTE HOST IDENTIFICATION HAS CHANGED`:* serveren er laget på nytt. `ssh-keygen -R <ip>`.
> - *Port 8000 svarer ikke:* Coolify-installasjonen kan ha feilet. `ssh root@<ip> "tail -50 /var/log/cloud-init-output.log"`.
> - *`dig` gir ingen IP:* navnetjenerne har ikke slått igjennom ennå. Test Hetzner direkte: `dig app.mittdomene.no @hydrogen.ns.hetzner.com +short`. Svarer den, er alt riktig satt opp, og du må bare vente.

---

## Steg 5 – Coolify

### 5.1 Registrer admin-bruker – nå

Åpne `coolify_url` (`http://<ip>:8000`) og registrer deg. **Den første som registrerer seg blir admin**, og siden ligger åpent på internett. Bruk et sterkt, unikt passord: forbindelsen er ukryptert HTTP helt til neste punkt er gjort.

Følg onboardingen og velg **localhost** som server (appene skal kjøre på samme server som Coolify).

### 5.2 Gi Coolify et domene

Sjekk først at `dig coolify.<domene> +short` gir serverens IP.

**Settings → General → URL:** sett `https://coolify.<domene>` og lagre. Traefik henter et Let's Encrypt-sertifikat. Åpne `https://coolify.<domene>` og logg inn der. Bruk denne adressen fra nå av.

### 5.3 Koble til GitHub

**Sources → New source → GitHub App.** Gi den et navn, velg instansens endepunkt (`https://coolify.<domene>`) som webhook-adresse, og trykk **Register with GitHub**. På GitHub: **Create GitHub App**, deretter **Install repositories** og velg bare workshop-repoet ditt.

GitHub må kunne nå Coolify for å si fra om nye pusher. Derfor gjør vi 5.2 først.

### 5.4 Legg til appen

**Projects → New resource → Private Repository (with GitHub App).** Velg repoet og branch `main`, og sett:

| Felt | Verdi |
|---|---|
| Build pack | `Dockerfile` |
| Base Directory | `/app` |
| Dockerfile Location | `/Dockerfile` |
| Ports Exposes | `3000` |
| Domains | `https://app.<domene>` |

Én innstilling til, før første deploy: under **Advanced → Build → Source commit availability** velger du **Available during build**. Coolify holder `SOURCE_COMMIT` utenfor bygget som standard for å utnytte Docker-cachen bedre, og da viser appen `unknown`.

Trykk **Deploy** og følg loggen. Du ser de samme stegene som da du bygget lokalt i steg 2.

**Sjekkpunkt: du skal nå se** `https://app.<domene>` med gyldig sertifikat (hengelås), teksten «Hei fra workshopen!» og en ekte commit-SHA. I Coolify står appen som **Running (healthy)**.

> **Feilsøking**
> - *Sertifikatfeil / «TRAEFIK DEFAULT CERT»:* DNS pekte ikke riktig da Traefik prøvde. Sjekk `dig`, vent litt, og start proxyen på nytt under **Servers → localhost → Proxy**. Ikke prøv mange ganger på rad: Let's Encrypt har rate limits.
> - *Noen andre registrerte seg først:* ikke prøv å redde serveren. Sett `coolify_ui_open = false`, kjør `tofu apply`, og be arrangøren lage serveren på nytt.
> - *GitHub App: «No public endpoint»:* instansens URL er ikke satt (5.2).
> - *Bygget feiler med «Dockerfile not found»:* Base Directory skal være `/app`, og Dockerfile Location `/Dockerfile`.
> - *502 Bad Gateway:* Ports Exposes er ikke `3000`, eller containeren har ikke startet. Se **Logs** på appen.
> - *Commit viser `unknown`:* «Source commit availability» sto ikke på «Available during build». Endre og deploy på nytt.
> - *Menyene heter noe annet:* Coolify oppdateres ofte, og navn flytter på seg. Se <https://coolify.io/docs>.

---

## Steg 6 – Lås ned

Dashboardet går nå gjennom Traefik på port 443. Portene 8000, 6001 og 6002 trengs ikke lenger.

**Sjekk først at du er logget inn via `https://coolify.<domene>`** – stenger du portene før domenet virker, stenger du deg selv ute. (Skulle det skje: sett verdien tilbake til `true` og kjør `apply`.)

I `infra/terraform.tfvars`:

```hcl
coolify_ui_open = false
```

```sh
cd infra
tofu plan     # skal vise: 0 to add, 1 to change, 0 to destroy (firewallen)
tofu apply
```

Legg merke til at Tofu endrer firewallen *in place*. Ingenting annet røres.

**Sjekkpunkt: du skal nå se** at den gamle adressen er død, mens domenet lever:

```sh
curl -m 5 http://$(tofu output -raw server_ip):8000    # timeout
curl -I https://coolify.mittdomene.no                   # HTTP 200 eller 302
```

> **Feilsøking**
> - *Planen vil endre eller erstatte mer enn firewallen:* stopp og les planen. Har du endret andre variabler?
> - *Sanntidsoppdateringer eller terminalen i Coolify virker ikke:* last siden på nytt via `https://`-adressen. De går nå gjennom 443.
> - *Stengt ute:* `coolify_ui_open = true` og `tofu apply`. Du er inne igjen på `http://<ip>:8000` i løpet av sekunder.

---

## Steg 7 – Første push

Endre teksten i `app/src/app.ts`:

```js
export const MESSAGE = "Hei fra Ola sin server!";
```

Testen sjekker at siden inneholder `MESSAGE`, så den følger med. Push:

```sh
git add app/src/app.ts
git commit -m "Change greeting"
git push
```

Nå skjer to ting parallelt:

- **GitHub Actions** (fanen Actions i repoet) kjører test, `docker build` og validering av `infra/`.
- **Coolify** får beskjed via GitHub-appen, bygger `app/Dockerfile` og bytter ut containeren (fanen Deployments på appen).

**Sjekkpunkt: du skal nå se** den nye teksten på `https://app.<domene>`, og at commit-SHA på siden er den samme som `git rev-parse HEAD`.

> **Feilsøking**
> - *Ingen deploy starter:* sjekk at **Advanced → Deployment → Auto deploy** står på «Deploy on push (webhooks)», at GitHub-appen er installert på riktig repo, og at du pushet til `main`.
> - *GitHub-appen leverer ikke:* på GitHub, se **Settings → GitHub Apps → din app → Advanced → Recent deliveries**. Feil der betyr at GitHub ikke når `https://coolify.<domene>`.
> - *Gammel tekst vises fortsatt:* deployen er ikke ferdig. Coolify bytter først når den nye containeren er frisk.
> - *Actions er rød, men appen ble deployet likevel:* helt riktig observert. Det er nettopp det ekstraoppgaven fikser.

### Ekstraoppgave B – deploy bare når testene er grønne

I hovedløypa deployer Coolify hver push, uansett om testene feiler. Nå flytter vi avgjørelsen til GitHub Actions: Coolify deployer bare når Actions ber om det, og Actions ber bare om det når alt er grønt.

1. **Skru av auto-deploy i Coolify:** appen → **Advanced → Deployment → Auto deploy** → «Manual deployments only».
2. **Skru på API-et:** **Settings → Advanced → API access** → Enabled.
3. **Lag et API-token:** **Keys & Tokens → API Tokens**, med bare rettigheten **Deploy**.
4. **Finn webhook-adressen:** appen → **Webhooks → Deploy webhook URL**.
5. **Legg dem inn i GitHub-repoet** under **Settings → Secrets and variables → Actions**:

   | Type | Navn | Verdi |
   |---|---|---|
   | Secret | `COOLIFY_WEBHOOK` | Deploy webhook URL |
   | Secret | `COOLIFY_TOKEN` | API-tokenet |
   | Variable | `COOLIFY_DEPLOY` | `true` |

6. Jobben `deploy` ligger allerede nederst i `.github/workflows/ci.yml`. Den har `needs: [test, build]`, og hopper over seg selv til variabelen `COOLIFY_DEPLOY` er satt.

**Sjekkpunkt: du skal nå se** at en push med en ødelagt test (endre f.eks. en forventet statuskode i `app/test/app.test.ts`) gir rød `test`, at `deploy` hoppes over, og at siden er uendret. Rett testen og push igjen: `deploy` kjører, og ny SHA går live.

> **Feilsøking**
> - *`deploy` står som «skipped» selv om alt er grønt:* `COOLIFY_DEPLOY` må være en *variable* (ikke secret) med verdien `true`, og pushen må gå til `main`.
> - *`curl` feiler med 401 eller 400:* tokenet er feil eller mangler Deploy-rettigheten. Husk at hele tokenet skal med, også delen før `|`.
> - *403 eller «API disabled»:* API-tilgang er ikke skrudd på (punkt 2).
> - *`curl` får ikke kontakt:* webhook-adressen må bruke `https://coolify.<domene>`, ikke `http://<ip>:8000`. Den porten stengte du i steg 6.

---

## Til slutt – rydde opp

Serveren er din å bruke videre, innenfor rammene dere har avtalt (se under). Vil du heller rydde opp:

```sh
cd infra
tofu destroy
```

Dette sletter firewallen og DNS-sonen. Serveren ble ikke laget av Tofu og blir stående: den slettes i Hetzner Console, av deg eller arrangøren. (Med `create_server = true` slettes også serveren.) Deretter:

- Sett navnetjenerne tilbake hos registraren hvis domenet skal brukes til noe annet.
- Slett GitHub-appen under **Settings → Developer settings → GitHub Apps** på GitHub.
- Slett API-tokenet i Hetzner Console.

### Hvis du beholder serveren

- **Én server per person.** Selskapet betaler, og arrangøren får varsel når et prosjekt passerer kostnadsgrensen for måneden. Trenger du mer, avklar det først.
- **Ta vare på `infra/terraform.tfstate` og `terraform.tfvars`.** Uten state kan ikke Tofu endre eller slette det den har laget. Ingen av dem skal i git.
- **Du har ansvaret** for å holde serveren oppdatert og låst ned. Skifter IP-en din, oppdaterer du `admin_cidrs` og kjører `tofu apply`.
- **Flere domener fikser du selv.** Du er Admin i ditt eget prosjekt og kan opprette nye DNS-soner der, enten i konsollen eller ved å utvide `dns.tf`. Pek domenets navnetjenere til Hetzner, og sett domenet på appen i Coolify.

## Neste steg

- **Remote state:** lokal state holder for én person. I et team legger dere state i en delt backend med låsing (f.eks. S3-kompatibel lagring), så ikke to kjører `apply` samtidig.
- **Flere apper:** legg til en ny ressurs i Coolify med domene `noe.<domene>`. Wildcarden gjør at DNS allerede er på plass.
- **Databaser:** Coolify kan sette opp Postgres, Redis med flere på samme server, med backup til S3.
- **Preview-deploys:** la Coolify bygge hver pull request på sitt eget subdomene.
- **Admin uten kappløp:** Coolifys installasjonsskript kan opprette admin-brukeren selv (`ROOT_USER_EMAIL` og `ROOT_USER_PASSWORD`), men da må passordet håndteres som en hemmelighet i cloud-init.
