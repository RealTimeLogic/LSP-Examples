# Share a Let's Encrypt certificate across an SMQ cluster

When one DNS name points to two SMQ brokers, either broker can receive an HTTPS connection or a Let's Encrypt validation request. The brokers automatically elect one member to renew the shared certificate. The others redirect shared-name HTTP-01 challenges to the elected issuer and install the renewed certificate and private key over their existing SMQ Multiplex Transport Layer (MTL) connections.

Each pair of brokers uses a distinct AES-256-GCM key. Certificate transfers require no additional port or file synchronization service. Each broker can also obtain a certificate for its individual hostname. That private key and the broker's ACME accounts stay on that node.

## Files

| File | Purpose |
| --- | --- |
| [mako.conf](mako.conf) | Selects the node, DNS names, cluster port, and ACME environment. |
| [www/.preload](www/.preload) | Starts an SMQ broker and attaches the certificate module to its [MTL connection](https://realtimelogic.com/ba/doc/en/lua/SMQ-Cluster.html#MTL). |
| [www/.lua/acme-cluster.lua](www/.lua/acme-cluster.lua) | Reusable certificate module for a Mako broker. |
| [www/smq.lsp](www/smq.lsp) | Accepts native SMQ and WebSocket connections at `/smq.lsp`. |

## Run the two-node example

1. Copy `mako.conf` and `www/` into a separate working directory on each host. Run the commands below from that directory as the account that runs Mako.
2. Set up DNS. Point the shared name (shown as `smq.example.com`) at both hosts. Point each node name (`node1.example.com` and `node2.example.com`) at its own host only. Let's Encrypt must be able to reach HTTP port 80 on both nodes. Clients use HTTPS port 443. Allow the brokers to reach each other on TCP port 1900, or change `clusterPort` on both.
3. Edit `mako.conf` on both hosts. Replace the example names and email address, set `thisNode` to the index of the current machine in `clusterNodes`, and set `acceptTerms = true` after accepting the Let's Encrypt subscriber agreement. Leave `production = false` for the first run.
4. Provision the two secrets described below, then start both brokers.

### Provision the broker password and transfer key

On **each** host, create a private directory under Mako's working directory. These commands assume a POSIX shell.

```sh
# Only the Mako account should be able to read its ACME state and private keys.
umask 077
mkdir -p acme
chmod 700 acme
```

For a new installation, run these commands once on node 1. Replace the example hostnames with your node-specific DNS names. The broker password is common to all nodes. Each transfer-key file names the **other** node in the pair.

```sh
# Generate the secrets independently and write them directly to private files.
openssl rand -hex 32 > acme/cluster-password
openssl rand -hex 32 | sed 's/.*/{"node2.example.com":"&"}/' > acme/cluster-keys.json
sed 's/node2[.]example[.]com/node1.example.com/' acme/cluster-keys.json > acme/node2-keys.json
```

Using SSH or your secrets manager, copy the password to the same path on node 2 and install `node2-keys.json` there as `acme/cluster-keys.json`. Remove the temporary `node2-keys.json` from node 1. Keep the password and key files outside `www/`, with mode `0600` on each host.

For three or more brokers, connect every pair over MTL. Generate one independent transfer key per unordered pair. On each node, its JSON object maps every other node's DNS hostname to the key shared with that peer.

### Start and verify

```sh
# Run from the directory containing mako.conf, acme/, and www/ on each host.
mako -c mako.conf -l::www
```

The replica logs `Cluster ACME: installed shared certificates via MTL` after installing the shared certificate. Verify the HTTPS listeners individually. Use the same shared hostname for TLS Server Name Indication (SNI) on both connections so that each broker returns the shared certificate.

```sh
# Replace the documentation IPs and shared name with your DNS values.
for ip in 192.0.2.10 192.0.2.11; do
  echo "$ip"
  openssl s_client -connect "$ip:443" -servername smq.example.com </dev/null 2>/dev/null |
    openssl x509 -noout -subject -issuer -dates -fingerprint -sha256
done
```

Both SHA-256 fingerprints should match. A staging issuer is expected on the first run. To obtain a publicly trusted certificate, set `production = true` on both nodes and restart them. Repeat the check and confirm the production issuer and matching fingerprints.

## Election and failover

The broker with the lexicographically highest cluster IP address among authenticated peers becomes the issuer. Addresses are compared as strings, so `192.0.2.9` ranks above `192.0.2.10`. The node hostname breaks an address tie. Use a full mesh in which each broker presents one consistent cluster-interface address to all its peers.

Each broker logs `Cluster ACME: elected issuer` with the selected hostname. It steps down when it discovers a higher-ranked peer and waits 15 seconds before promoting itself at startup or after losing the issuer. It inherits the cached certificate and renewal schedule. A change of issuer alone does not trigger issuance. A one-minute check retries missed certificate updates.

To check failover in staging, stop the elected broker and watch the survivor log its own hostname. Check its HTTPS fingerprint. Restart the former issuer and check the election logs, challenge routing, and both HTTPS listeners. A certificate renewed during the outage propagates back to the returning peer. Brokers use the leaf certificate's signed validity dates to reconcile changes.

A network partition can elect an issuer on each side. HTTP-01 issuance still requires the public addresses used by the CA to reach a broker that can serve or redirect the challenge. Withdraw an unavailable address from public routing when necessary.

## Use the module in an existing broker

Copy [acme-cluster.lua](www/.lua/acme-cluster.lua) into the broker application's `.lua/` directory, provision the transfer keys, and add the `xacme` table from [mako.conf](mako.conf) to each node's configuration. Keep the existing broker, cluster password, and connection manager. Pass the broker's live MTL instance to `configure` once at startup.

```lua
-- 'mtl' is the same instance that the broker passed to smq.cluster.create.
local closeAcme = appreq"acme-cluster".configure(require"loadconf".xacme, mtl)

function onunload()
   closeAcme()
   -- Continue with the existing broker and transport cleanup here.
end
```

`configure(config, mtl)` accepts a Lua table and an SMQ MTL instance. It returns a function with no arguments that stops the module's ACME service, channels, redirect, and timer. The module installs the configured certificates on Mako's HTTPS listeners. Include every hostname these listeners need in the shared or node-local list.

| Configuration field | Type and use |
| --- | --- |
| `nodeHost` | Optional string. This broker's lowercase, node-specific DNS hostname for pairwise authentication and HTTP-01 redirects. Defaults to the first entry in `localDomains`. Required when that list is empty. |
| `sharedDomains` | Nonempty array of unique lowercase DNS names. Use the same list on every node. Its order determines the TLS installation order. Enter explicit hostnames for HTTP-01 validation. |
| `localDomains` | Optional array of node-specific DNS names. Defaults to an empty list. Keep these distinct from the shared names. |
| `peerKeys` | String. Path under Mako's home directory to the private JSON map of peer hostnames to pairwise keys, each encoded as 64 hexadecimal digits. |
| `email` | String. ACME contact address for a node obtaining certificates. |
| `acceptTerms` | Boolean. Must be `true` on a node obtaining certificates. |
| `production` | Boolean. Set explicitly to `false` for staging or `true` for production. The underlying runtime defaults to production when omitted. |
| `onReady` | Optional function receiving the shared-domain ACME runtime when this node becomes the ready issuer. It can run again after a later election. |

## Troubleshooting

- **HTTP-01 validation fails.** Check that every advertised address accepts HTTP on port 80 and that the elected node's hostname resolves to that node alone. The issuer must receive the challenge token path unchanged.
- **Only one broker serves the new certificate.** Check that the election logs agree, each key file names the opposite peer, both entries contain the same pairwise key, and the Mako account can write to its local `acme/` directory.
- **An SMQ client cannot connect.** Use `/smq.lsp` with an SMQ client. The example broker accepts anonymous clients. An existing broker can keep its own client authentication when you add the certificate module.
