import { util } from '@kit.ArkTS';
import { base64UrlEncode, base64UrlEncodeUtf8 } from '../net/Base64Url';
import { DpopKeyPair, DpopPublicJwk, randomUuidV4, sha256Base64Url, generateDpopKeyPair } from '../net/Crypto';
import { stripQueryAndHash } from '../net/UrlUtil';
import { CredentialStore, StoredCredential } from './CredentialStore';

const DPOP_TYP = 'dpop+jwt';
const DPOP_ALG = 'ES256';

export interface DpopProofInput {
  method: string;
  url: string;
  accessToken?: string;
}

interface DpopProofHeader {
  typ: string;
  alg: string;
  jwk: DpopPublicJwk;
}

interface DpopProofPayload {
  htm: string;
  /** The server normalizes the request URL the same way: query and fragment are dropped. */
  htu: string;
  jti: string;
  iat: number;
  ath?: string;
}

/**
 * Crypto exposes signing but no JWK import, so a key from a previous process cannot be rebuilt.
 * Signers stay cached by their private JWK text for this process only.
 */
const signerCache: Map<string, DpopSigner> = new Map<string, DpopSigner>();

export class DpopSigner {
  private keyPair: DpopKeyPair;
  private privateJwkJson: string;

  constructor(keyPair: DpopKeyPair) {
    this.keyPair = keyPair;
    this.privateJwkJson = JSON.stringify(keyPair.privateJwk);
    signerCache.set(this.privateJwkJson, this);
  }

  /** The exact string persisted as `StoredCredential.dpopPrivateJwk`. */
  get privateKeyJwkJson(): string {
    return this.privateJwkJson;
  }

  static async loadOrCreate(store: CredentialStore): Promise<DpopSigner> {
    const credential: StoredCredential | null = await store.load();
    const storedJwk: string | undefined = credential === null ? undefined : credential.dpopPrivateJwk;
    if (storedJwk !== undefined && storedJwk.length > 0) {
      const cached: DpopSigner | undefined = signerCache.get(storedJwk);
      if (cached !== undefined) {
        return cached;
      }
      throw new Error('The DPoP private key cannot be restored in a new process; pair again (waiting for Crypto to import a JWK)');
    }
    const keyPair: DpopKeyPair = await generateDpopKeyPair();
    return new DpopSigner(keyPair);
  }

  private async accessTokenHash(encoder: util.TextEncoder, accessToken: string): Promise<string> {
    return await sha256Base64Url(encoder.encodeInto(accessToken));
  }

  async createProof(input: DpopProofInput): Promise<string> {
    const encoder: util.TextEncoder = new util.TextEncoder();
    const header: DpopProofHeader = {
      typ: DPOP_TYP,
      alg: DPOP_ALG,
      jwk: this.keyPair.publicJwk,
    };
    const payload: DpopProofPayload = {
      htm: input.method.toUpperCase(),
      htu: stripQueryAndHash(input.url),
      jti: randomUuidV4(),
      iat: Math.floor(Date.now() / 1000),
    };
    if (input.accessToken !== undefined) {
      payload.ath = await this.accessTokenHash(encoder, input.accessToken);
    }
    const headerPart: string = base64UrlEncodeUtf8(JSON.stringify(header));
    const payloadPart: string = base64UrlEncodeUtf8(JSON.stringify(payload));
    const signingInput: string = `${headerPart}.${payloadPart}`;
    const signature: Uint8Array = await this.keyPair.sign(encoder.encodeInto(signingInput));
    return `${signingInput}.${base64UrlEncode(signature)}`;
  }
}
