# Identity in a partitia app

Who answers what when a person or an agent uses a partitia app, and where provisioning fits.
Written 2026-12-18. `partitia-signin` was named `partitia-cognito` until that day.

The rest is in:
- the decisions: the cnfs docs repo, unit `signin` (D3, D4) and unit `iam`;
- the sign-in flow in detail: `DIAGRAMS.md` §2;
- the code: each gem's README.

## The short version

| Part | Answers | Holds | Shared by |
|---|---|---|---|
| **The IdP** (Authentik in development; Zitadel planned, self-hosted or Zitadel Cloud) | "Is this really Jane?" (authentication) | The company's directory of people: passwords, passkeys, MFA | Every app |
| **partitia-signin** | "Send them to the IdP and check what comes back" | Nothing: no tables | One app |
| **partitia-iam** | "Who is Jane *in this app*, and what may she do?" (authorization) | Principals (human **and** machine), accounts, credentials, identity links, roles (planned) | One app, or one tenant |

The rules:
- signin never touches iam's tables, and iam never talks to the IdP. signin hands what the IdP
  vouched for to a resolver slot, which the app wires to iam.
- Neither gem depends on the other. An app can run iam without signin: an API, an agent runtime,
  or a worker whose principals are all machines.
- Humans and agents are both iam principals, governed by the same roles. Only how they prove who
  they are differs.

The AWS names were misleading. AWS Cognito *is* an IdP; partitia's sign-in gem is not, hence
the rename. partitia-iam is close to AWS IAM in spirit: every actor has an identity there, and
permissions live there.

## 1. The parts

```mermaid
flowchart LR
  person([A person])
  agent([An agent or service])

  subgraph external["Outside the app"]
    idp["IdP<br/>(Authentik, Zitadel)<br/>the company's directory"]
  end

  subgraph app["A partitia app"]
    signin["partitia-signin<br/>the door: OIDC redirect,<br/>verify the token, session"]
    iam["partitia-iam<br/>principals, accounts,<br/>credentials, identity links,<br/>roles"]
    engines["The app and its engines<br/>(appwork crm, hr, ...)"]
  end

  person -- "signs in" --> signin
  signin -- "OIDC" --> idp
  signin -- "resolver slot:<br/>who is (issuer, subject)?" --> iam
  agent -- "access key" --> iam
  engines -- "current principal,<br/>may they?" --> iam
```

## 2. A person signs in

signin goes to the IdP directly. iam is asked only after the IdP has vouched for the person.

```mermaid
sequenceDiagram
  actor Jane as Jane (browser)
  participant S as partitia-signin
  participant IdP as IdP
  participant I as partitia-iam

  Jane->>S: Sign in
  S->>IdP: Redirect (authorization code + PKCE)
  Jane->>IdP: Password, passkey, MFA
  IdP->>S: Code, then a signed ID token (issuer, sub, email)
  S->>S: Verify the signature, nonce, audience
  S->>I: Resolve (issuer, sub, email)
  I->>I: Find the identity link, or link a pre-made principal by verified email
  I-->>S: Jane's principal
  S-->>Jane: Session, in the app as Jane
```

## 3. An agent acts

Agents never pass through signin or the IdP. They are iam machine principals with iam-issued
access keys, under the same roles as people.

```mermaid
sequenceDiagram
  participant A as Agent (machine principal)
  participant App as The app
  participant I as partitia-iam

  A->>App: Request, signed with its access key
  App->>I: Verify the key
  I-->>App: The agent's principal
  App->>I: May this principal do this?
  I-->>App: Yes or no (its roles)
```

## 4. Someone joins: provisioning

The source of truth (HR) feeds two places, separately:
- **iam, in process:** the HR engine runs in the same Rails app, so it publishes a
  `Rails.event`, and iam's subscriber creates or disables the principal and sets its roles.
- **The IdP, over SCIM:** this crosses a network boundary, which is what SCIM is for. The HR
  engine is the SCIM client and the IdP is the server.

iam never pushes into the IdP. The IdP is shared by many apps and belongs to the company; one app
must not write into it.

```mermaid
flowchart LR
  hr["appwork HR engine<br/>(source of truth:<br/>joiners and leavers)"]
  iam["partitia-iam<br/>principal + roles<br/>in this app"]
  idp["IdP<br/>can sign in"]
  okta["A B2B customer's<br/>Okta or Entra ID"]
  iamscim["iam's SCIM server<br/>(that customer's tenant)"]

  hr -- "in process:<br/>hr.employee.hired" --> iam
  hr -- "SCIM (client to server)" --> idp
  okta -. "SCIM, B2B only, later" .-> iamscim
  iamscim --> iam
```

The first sign-in closes the loop. The IdP vouches for Jane's verified email, and iam links her
to the principal HR made (diagram 2's "link a pre-made principal").

## 5. Where each part's data lives

```mermaid
flowchart TB
  subgraph company["Shared: one per company"]
    idp[("IdP<br/>people, credentials")]
  end
  subgraph tenantA["Tenant A's database"]
    iamA[("iam: principals, links, roles")]
    dataA[("the engines' data")]
  end
  subgraph tenantB["Tenant B's database"]
    iamB[("iam: principals, links, roles")]
    dataB[("the engines' data")]
  end
  idp -. "vouches for identities" .-> iamA
  idp -. "vouches for identities" .-> iamB
```

With partitia-tenanted, iam's tables are in each tenant's database, so a principal belongs to one
tenant. A single-tenant app has one such database. signin owns no data.

Planned (unit `signin`'s roadmap): per-tenant SSO, where each tenant may name its *own* IdP
(Acme's Okta). The IdP box above then becomes one per tenant, chosen by home realm discovery.

## Terms

| Term | Meaning here |
|---|---|
| IdP | Identity provider: the directory that authenticates people (Authentik, Zitadel, Okta) |
| OIDC | OpenID Connect: the standard signin uses to talk to any IdP |
| Principal | iam's actor: a `HumanPrincipal` or a `MachinePrincipal` |
| Identity link | iam's record mapping an IdP identity (issuer, subject) to a principal |
| Resolver slot | `Partitia::Signin.identity_resolver`: where the app wires signin to iam |
| SCIM | A standard REST API for creating, updating and deactivating users; a source pushes to a receiver |
| Provisioning | Creating and removing accounts as people join and leave |
| JIT | Just-in-time: a principal is made at a stranger's first sign-in (public apps) |
