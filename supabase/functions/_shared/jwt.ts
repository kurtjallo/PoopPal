const encode = (bytes: Uint8Array) =>
	btoa(String.fromCharCode(...bytes)).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
const encodeJson = (value: unknown) => encode(new TextEncoder().encode(JSON.stringify(value)));

/** Signs a token with an Apple `.p8` key. Sign in with Apple and APNs use the same format. */
export async function signAppleToken(p8: string, keyId: string, claims: Record<string, unknown>): Promise<string> {
	const der = Uint8Array.from(atob(p8.replace(/-----[A-Z ]+-----|\s/g, "")), (char) => char.charCodeAt(0));
	const algorithm = { name: "ECDSA", namedCurve: "P-256", hash: "SHA-256" };
	const key = await crypto.subtle.importKey("pkcs8", der, algorithm, false, ["sign"]);
	const unsigned = `${encodeJson({ alg: "ES256", kid: keyId })}.${encodeJson(claims)}`;
	const signature = await crypto.subtle.sign(algorithm, key, new TextEncoder().encode(unsigned));
	return `${unsigned}.${encode(new Uint8Array(signature))}`;
}

export const nowInSeconds = () => Math.floor(Date.now() / 1000);
