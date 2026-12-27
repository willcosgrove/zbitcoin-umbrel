# What other apps on this Umbrel need to use zbitcoin as their Bitcoin node and as their
# Electrum server. umbrelOS sources this file in bash, as root, with `set -euo pipefail`,
# each time this app starts and each time an app starts that has zbitcoin selected for
# "bitcoin" or "electrs" in its settings; a command that fails here stops that start. It
# sets EXPORTS_APP_DIR to this app's directory first.
#
# The app's manifest says `implements: [bitcoin, electrs]`, which is what puts zbitcoin
# in those two selectors. The APP_BITCOIN_* and APP_ELECTRS_* names at the end are the
# ones the Bitcoin Node and Electrs apps export, and the ones an app such as mempool reads.

# The node's address on the network all Umbrel apps share. The address is unused by every
# app of getumbrel/umbrel-apps as of 2026-12-21.
export APP_ZBITCOIN_NODE_IP="10.21.21.214"
# The ports inside the container. The app runs the node with -rpcport=8332 on every
# chain, as the Bitcoin Node app does; this RPC port is not published on the machine itself.
export APP_ZBITCOIN_RPC_PORT="8332"
export APP_ZBITCOIN_ELECTRUM_PORT="50001"
# The ZeroMQ ports, those of the Bitcoin Node app. entrypoint.sh in the bundle opens them.
export APP_ZBITCOIN_ZMQ_RAWBLOCK_PORT="28332"
export APP_ZBITCOIN_ZMQ_RAWTX_PORT="28333"
export APP_ZBITCOIN_ZMQ_HASHBLOCK_PORT="28334"
export APP_ZBITCOIN_ZMQ_SEQUENCE_PORT="28335"
export APP_ZBITCOIN_ZMQ_HASHTX_PORT="28336"

# The chain, in the Bitcoin Node app's words. ZBITCOIN_CHAIN is in settings.yml only once
# the owner has changed it in the app's settings; the app's own default is mainnet.
export APP_ZBITCOIN_NETWORK="mainnet"
case "$(yq e '.environment[] | select(.name == "ZBITCOIN_CHAIN") | .value' "${EXPORTS_APP_DIR}/settings.yml" 2>/dev/null || true)" in
	signet) APP_ZBITCOIN_NETWORK="signet" ;;
	testnet4) APP_ZBITCOIN_NETWORK="testnet4" ;;
	test) APP_ZBITCOIN_NETWORK="testnet" ;;
	regtest) APP_ZBITCOIN_NETWORK="regtest" ;;
esac
# Electrs calls mainnet "bitcoin".
export APP_ZBITCOIN_NETWORK_ELECTRS="${APP_ZBITCOIN_NETWORK}"
if [[ "${APP_ZBITCOIN_NETWORK_ELECTRS}" == "mainnet" ]]; then
	APP_ZBITCOIN_NETWORK_ELECTRS="bitcoin"
fi

# The RPC login for other apps: made once and kept in .env beside this file, which an
# update of the app does not replace. The node is given only the salted hash of the
# password (-rpcauth), so the password is in no command line and not on the status page.
ZBITCOIN_ENV_FILE="${EXPORTS_APP_DIR}/.env"
if ! grep -q '^export APP_ZBITCOIN_RPC_AUTH=' "${ZBITCOIN_ENV_FILE}" 2>/dev/null; then
	zbitcoin_rpc_pass="$(openssl rand -hex 32)"
	zbitcoin_rpc_salt="$(openssl rand -hex 16)"
	zbitcoin_rpc_hash="$(printf '%s' "${zbitcoin_rpc_pass}" | openssl dgst -sha256 -hmac "${zbitcoin_rpc_salt}" | sed 's/^.* //')"
	(
		umask 077
		{
			echo "export APP_ZBITCOIN_RPC_USER='umbrel'"
			echo "export APP_ZBITCOIN_RPC_PASS='${zbitcoin_rpc_pass}'"
			echo "export APP_ZBITCOIN_RPC_AUTH='umbrel:${zbitcoin_rpc_salt}\$${zbitcoin_rpc_hash}'"
		} >"${ZBITCOIN_ENV_FILE}.new"
		mv "${ZBITCOIN_ENV_FILE}.new" "${ZBITCOIN_ENV_FILE}"
	)
	unset zbitcoin_rpc_pass zbitcoin_rpc_salt zbitcoin_rpc_hash
fi
. "${ZBITCOIN_ENV_FILE}"

# The RPC login for the owner's computers, user "lan", from the password set in the app's
# settings. It is apart from the login above, which stays as it is whether this one is on or
# off. The salt is that login's: random, and the same at every start, so that the container
# is not made anew for nothing. A password under 12 characters makes no login.
export APP_ZBITCOIN_LAN_RPC_AUTH=""
zbitcoin_lan_pass="$(yq e '.environment[] | select(.name == "ZBITCOIN_LAN_RPC_PASSWORD") | .value' "${EXPORTS_APP_DIR}/settings.yml" 2>/dev/null || true)"
if [[ ${#zbitcoin_lan_pass} -ge 12 ]]; then
	zbitcoin_lan_salt="${APP_ZBITCOIN_RPC_AUTH#*:}"
	zbitcoin_lan_salt="${zbitcoin_lan_salt%%\$*}"
	APP_ZBITCOIN_LAN_RPC_AUTH="lan:${zbitcoin_lan_salt}\$$(printf '%s' "${zbitcoin_lan_pass}" | openssl dgst -sha256 -hmac "${zbitcoin_lan_salt}" | sed 's/^.* //')"
	unset zbitcoin_lan_salt
fi
unset zbitcoin_lan_pass

# The standard names. Each is set only when nothing has set it yet, as the Bitcoin Knots
# and Fulcrum apps do it: an app that selected zbitcoin for one of the two and another app
# for the other keeps the other app's values for that one.
#
# Only what zbitcoin serves is here: its RPC, its ZeroMQ ports, and its Electrum server.
# Its data directory is not Bitcoin Core's, so APP_BITCOIN_DATA_DIR and the P2P and Tor
# names are left unset on purpose.
for zbitcoin_name in \
	BITCOIN_NODE_IP:NODE_IP \
	BITCOIN_RPC_PORT:RPC_PORT \
	BITCOIN_RPC_USER:RPC_USER \
	BITCOIN_RPC_PASS:RPC_PASS \
	BITCOIN_ZMQ_RAWBLOCK_PORT:ZMQ_RAWBLOCK_PORT \
	BITCOIN_ZMQ_RAWTX_PORT:ZMQ_RAWTX_PORT \
	BITCOIN_ZMQ_HASHBLOCK_PORT:ZMQ_HASHBLOCK_PORT \
	BITCOIN_ZMQ_SEQUENCE_PORT:ZMQ_SEQUENCE_PORT \
	BITCOIN_ZMQ_HASHTX_PORT:ZMQ_HASHTX_PORT \
	BITCOIN_NETWORK:NETWORK \
	BITCOIN_NETWORK_ELECTRS:NETWORK_ELECTRS \
	ELECTRS_NODE_IP:NODE_IP \
	ELECTRS_NODE_PORT:ELECTRUM_PORT; do
	zbitcoin_standard="APP_${zbitcoin_name%%:*}"
	zbitcoin_own="APP_ZBITCOIN_${zbitcoin_name#*:}"
	if [[ -z "${!zbitcoin_standard:-}" ]]; then
		export "${zbitcoin_standard}=${!zbitcoin_own}"
	fi
done
unset zbitcoin_name zbitcoin_standard zbitcoin_own
