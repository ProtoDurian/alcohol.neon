import { expect, test } from 'bun:test';
import { p384 } from '@noble/curves/nist.js';
import {
  callbackCode,
  claims,
  client,
  type Device,
  Logto,
  logto,
  type Response,
  redirect,
  resource,
} from '../src/auth/logto';
import { Auth, type State } from '../src/auth/session';

const encode = (value: object) => Buffer.from(JSON.stringify(value)).toString('base64url');
const { secretKey, publicKey } = p384.keygen();
const point = p384.Point.fromBytes(publicKey).toBytes(false);
const key = {
  kid: 'fake',
  kty: 'EC',
  crv: 'P-384',
  alg: 'ES384',
  x: Buffer.from(point.slice(1, 49)).toString('base64url'),
  y: Buffer.from(point.slice(49)).toString('base64url'),
};
const jwt = (payload: object, alg = 'ES384') => {
  const input = [encode({ kid: 'fake', alg }), encode(payload)].join('.');
  const signature = p384.sign(new TextEncoder().encode(input), secretKey);
  return `${input}.${Buffer.from(signature).toString('base64url')}`;
};
const response = (body: object, status = 200, location = '', cookies: string[] = []): Response => ({
  body: JSON.stringify(body),
  status,
  location,
  cookies,
});
const issuer = `${logto}/oidc`;
function fixture() {
  let saved: string | null = null;
  const states: State[] = [];
  const timings: unknown[] = [];
  const requests: string[] = [];
  const calls: Record<string, string>[] = [];
  let state = '';
  let nonce = '';
  let challenge = '';
  const grants: string[] = [];
  const revoked: string[] = [];
  const setup = {
    expired: false,
    offline: false,
    wrongNonce: false,
    wrongState: false,
    newUser: false,
    linked: false,
  };
  const device: Device = {
    random: async () => crypto.randomUUID(),
    challenge: async verifier => new Bun.CryptoHasher('sha256').update(verifier).digest('base64url'),
    google: async () => jwt({ sub: 'user', email_verified: true }),
    apple: async (_, state) => ({ token: jwt({ nonce: 'apple-nonce' }), state, code: 'apple-code' }),
    browser: async url => {
      const params = new URL(url).searchParams;
      state = params.get('state') ?? '';
      nonce = params.get('nonce') ?? '';
      challenge = params.get('code_challenge') ?? '';
      expect(params.get('direct_sign_in')).toBe('social:google');
      return `${redirect}?code=code&state=${state}`;
    },
    async request(url, method, headers, body) {
      const { pathname, searchParams } = new URL(url);
      requests.push(pathname);
      if (pathname.endsWith('openid-configuration')) {
        if (setup.offline) throw new Error('offline');
        return response({
          issuer,
          authorization_endpoint: `${issuer}/auth`,
          token_endpoint: `${issuer}/token`,
          jwks_uri: `${issuer}/keys`,
          revocation_endpoint: `${issuer}/revoke`,
        });
      }
      if (pathname === '/oidc/auth') {
        state = searchParams.get('state') ?? '';
        nonce = searchParams.get('nonce') ?? '';
        challenge = searchParams.get('code_challenge') ?? '';
        expect(searchParams.get('resource')).toBe(resource);
        expect(searchParams.get('code_challenge_method')).toBe('S256');
        return response({}, 302, '/sign-in', ['interaction=fake; HttpOnly']);
      }
      if (pathname.startsWith('/api/experience')) {
        expect(headers.Cookie).toContain('interaction=fake');
        const data = JSON.parse(body ?? '{}');
        calls.push(data);
        if (pathname.endsWith('authorization-uri'))
          return response({
            verificationId: 'apple',
            authorizationUri: 'https://appleid.apple.com/?nonce=apple-nonce',
          });
        if (pathname.endsWith('verify') && data.connectorData?.credential)
          expect(headers.Cookie).toContain(`g_csrf_token=${data.connectorData.g_csrf_token}`);
        if (pathname.endsWith('identification') && setup.newUser && data.verificationId) {
          return calls.some(call => call.interactionEvent === 'Register')
            ? response({ code: 'user.missing_profile', data: { missingProfile: ['username'] } }, 400)
            : response({ code: 'user.user_not_exist' }, 404);
        }
        if (pathname.endsWith('identification') && setup.linked && !data.linkSocialIdentity)
          return response({ code: 'user.identity_not_exist', data: { relatedUser: {} } }, 404);
        if (pathname.endsWith('identification')) return { ...response({}, 201), body: 'Created' };
        if (pathname.endsWith('submit')) return response({ redirectTo: '/finish' });
        return response({ verificationId: 'verified' });
      }
      if (pathname === '/finish')
        return response({}, 302, `${redirect}?code=code&state=${setup.wrongState ? 'wrong' : state}`);
      if (pathname === '/oidc/token') {
        const form = new URLSearchParams(body ?? '');
        if (form.get('grant_type') === 'authorization_code') {
          const verifier = form.get('code_verifier');
          if (!verifier || (await device.challenge(verifier)) !== challenge)
            return response({ error: 'invalid_grant' }, 400);
          return response({
            id_token: jwt({
              iss: issuer,
              aud: client,
              nonce: setup.wrongNonce ? 'wrong' : nonce,
              sub: 'user',
              name: 'Ada',
              exp: Date.now() / 1000 + 600,
            }),
            refresh_token: 'first',
          });
        }
        grants.push(form.get('refresh_token') ?? '');
        expect(form.get('resource')).toBe(resource);
        return setup.expired
          ? response({ error: 'invalid_grant' }, 400)
          : response({ refresh_token: 'rotated', access_token: 'access', expires_in: 600 });
      }
      if (pathname === '/oidc/keys') return response({ keys: [key] });
      if (pathname === '/oidc/revoke') revoked.push(new URLSearchParams(body ?? '').get('token') ?? '');
      if (pathname.endsWith('/Apple')) expect(method).toBe('PUT');
      return response({ principal: { username: 'Ada' } });
    },
  };
  const store = {
    read: async () => saved,
    save: async (value: string) => {
      saved = value;
    },
    clear: async () => {
      saved = null;
    },
  };
  const auth = new Auth(
    device,
    store,
    state => states.push(state),
    entry => timings.push(entry),
  );
  return { auth, device, states, requests, calls, timings, setup, store, grants, revoked };
}
const ask = async () => 'sample';
test('Google signs in once, rotates its grant and clears storage before revocation', async () => {
  const { auth, states, store, requests, timings, revoked } = fixture();
  await auth.restore();
  await Promise.all([auth.signIn('google', ask), auth.signIn('google', ask)]);
  expect(states).toEqual([{ status: 'signedOut' }, { status: 'busy' }, { status: 'signedIn', name: 'Ada' }]);
  expect(timings).toEqual([{ method: 'google', ms: expect.any(Number) }]);
  expect(JSON.parse((await store.read()) ?? '{}').refresh).toBe('rotated');
  await auth.signOut();
  expect(states.at(-1)).toEqual({ status: 'signedOut' });
  expect(requests.at(-1)).toBe('/oidc/revoke');
  expect(revoked).toEqual(['rotated']);
  expect(await store.read()).toBeNull();
});
test('cancellation quietly returns to the buttons', async () => {
  const { auth, device, states, store, timings } = fixture();
  device.google = async () => null;
  await auth.restore();
  await auth.signIn('google', ask);
  expect(states.at(-1)).toEqual({ status: 'signedOut' });
  expect(await store.read()).toBeNull();
  expect(timings).toHaveLength(0);
});
test('reject wrong state, lookalike callbacks and duplicate state', async () => {
  const { auth, setup, states, requests } = fixture();
  setup.wrongState = true;
  await auth.restore();
  await auth.signIn('google', ask);
  expect(states.at(-1)?.status).toBe('failed');
  expect(requests).not.toContain('/oidc/token');
  expect(() => callbackCode(`${redirect}X?code=c&state=s`, 's')).toThrow();
  expect(() => callbackCode(`${redirect}?code=c&state=s&state=s`, 's')).toThrow();
});
test('reject wrong Apple nonce before verification and wrong Logto nonce before storage', async () => {
  const { auth, device, states, requests, setup, store } = fixture();
  device.apple = async (_, state) => ({ token: jwt({ nonce: 'wrong' }), state, code: 'code' });
  await auth.restore();
  await auth.signIn('apple', ask);
  expect(states.at(-1)?.status).toBe('failed');
  expect(requests.some(path => path.endsWith('/verify'))).toBe(false);
  setup.wrongNonce = true;
  await auth.signIn('google', ask);
  expect(states.at(-1)?.status).toBe('failed');
  expect(await store.read()).toBeNull();
});
test('offline restore keeps the session, expired grant clears it', async () => {
  const { auth, store, states, setup } = fixture();
  await store.save(JSON.stringify({ idToken: jwt({ sub: 'user' }), refresh: 'old', expires: 0 }));
  setup.offline = true;
  await auth.restore();
  expect(states.at(-1)?.status).toBe('retry');
  expect(await store.read()).toBeTruthy();
  setup.offline = false;
  setup.expired = true;
  await auth.restore();
  expect(states.at(-1)?.status).toBe('signedOut');
  expect(await store.read()).toBeNull();
});
test('Apple sends the one-use code to zinc and links a related account', async () => {
  const { auth, requests, setup, calls, store } = fixture();
  setup.linked = true;
  await auth.restore();
  await auth.signIn('apple', ask);
  expect(requests).toContain('/api/v1.0/User/Me/Apple');
  expect(calls.some(call => call.linkSocialIdentity)).toBe(true);
  expect(auth.takeLinkNotice()).toBe('Signed in to your existing account with Apple.');
  expect(auth.takeLinkNotice()).toBeNull();
  expect(await store.read()).not.toContain('apple-code');
});
test('email registration asks for a valid username', async () => {
  const { auth, setup, states, calls } = fixture();
  setup.newUser = true;
  const answers = ['test@example.invalid', '123456', '1bad', 'Ada_2'];
  await auth.restore();
  await auth.signIn('email', async () => answers.shift() ?? '');
  expect(calls).toContainEqual({ type: 'username', value: 'Ada_2' });
  expect(states.at(-1)?.status).toBe('signedIn');
});
test('web fallback uses direct sign-in when Google native is unavailable', async () => {
  const { auth, device, states } = fixture();
  device.google = undefined;
  await auth.restore();
  await auth.signIn('google', ask);
  expect(states.at(-1)?.status).toBe('signedIn');
});

test('a refresh that finishes after sign-out cannot restore the session', async () => {
  const { auth, device, states, store } = fixture();
  await auth.restore();
  await auth.signIn('google', ask);
  const current = JSON.parse((await store.read()) ?? '{}');
  await store.save(JSON.stringify({ ...current, expires: 0 }));
  const request = device.request;
  const started = Promise.withResolvers<void>();
  const resume = Promise.withResolvers<void>();
  device.request = async (url, method, headers, body) => {
    if (url.endsWith('/token')) {
      started.resolve();
      await resume.promise;
    }
    return request(url, method, headers, body);
  };
  const refreshing = auth.restore();
  await started.promise;
  const cleanup = auth.signOut();
  resume.resolve();
  await Promise.all([cleanup, refreshing]);
  expect(states.at(-1)?.status).toBe('signedOut');
  expect(await store.read()).toBeNull();
});

test('reject a tampered ID token before persisting anything', async () => {
  const { auth, device, states, store } = fixture();
  const request = device.request;
  device.request = async (url, method, headers, body) => {
    const result = await request(url, method, headers, body);
    if (!url.endsWith('/token')) return result;
    const data = JSON.parse(result.body);
    const [header, payload, signature] = data.id_token.split('.');
    data.id_token = [header, encode({ ...claims(payload), name: 'Changed' }), signature].join('.');
    return response(data);
  };
  await auth.restore();
  await auth.signIn('google', ask);
  expect(states.at(-1)?.status).toBe('failed');
  expect(await store.read()).toBeNull();
});

test.each(['apple', 'google'] as const)('1 %s completes registration with a plain Created response', async method => {
  const { auth, states, setup, device, calls } = fixture();
  setup.newUser = true;
  const request = device.request;
  device.request = async (...args) => {
    const result = await request(...args);
    if (result.body.includes('user.user_not_exist')) return response({ code: 'user.identity_not_exist' }, 404);
    return result;
  };
  await auth.restore();
  await auth.signIn(method, async () => 'Ada_2');
  expect(calls).toContainEqual({ type: 'username', value: 'Ada_2' });
  expect(states.at(-1)?.status).toBe('signedIn');
});

async function expiredSession() {
  const f = fixture();
  await f.store.save(
    JSON.stringify({
      idToken: jwt({ sub: 'user', name: 'Ada' }),
      refresh: 'old',
      access: 'access',
      expires: 0,
      web: false,
      name: 'Ada',
      provisioned: true,
    }),
  );
  return f;
}

test('2 save the rotated grant before a failed key fetch and retry with it', async () => {
  const { auth, device, store, states, grants } = await expiredSession();
  const request = device.request;
  let broken = true;
  device.request = async (...args) => {
    const result = await request(...args);
    if (args[0].endsWith('/token'))
      return response({
        ...JSON.parse(result.body),
        id_token: jwt({ iss: issuer, aud: client, sub: 'user', name: 'Ada', exp: Date.now() / 1000 + 600 }),
      });
    if (args[0].endsWith('/keys') && broken) throw new Error('offline');
    return result;
  };
  await auth.restore();
  expect(states.at(-1)?.status).toBe('retry');
  expect(JSON.parse((await store.read()) ?? '{}').refresh).toBe('rotated');
  broken = false;
  await auth.restore();
  expect(grants).toEqual(['old', 'rotated']);
  expect(states.at(-1)?.status).toBe('signedIn');
});

test.each([302, 401])('3 preserve a session on discovery HTTP %i', async status => {
  const { auth, device, states, store } = await expiredSession();
  const request = device.request;
  device.request = async (...args) =>
    args[0].endsWith('openid-configuration') ? response({}, status) : request(...args);
  await auth.restore();
  expect(states.at(-1)?.status).toBe('retry');
  expect(await store.read()).toBeTruthy();
});

test('3 a missing signing key keeps the session, a verified changed subject clears it', async () => {
  const { auth, device, states, store } = await expiredSession();
  const request = device.request;
  let missing = true;
  device.request = async (...args) => {
    const result = await request(...args);
    if (args[0].endsWith('/token'))
      return response({
        ...JSON.parse(result.body),
        id_token: jwt({ iss: issuer, aud: client, sub: 'another', exp: Date.now() / 1000 + 600 }),
      });
    if (args[0].endsWith('/keys') && missing) return response({ keys: [] });
    return result;
  };
  await auth.restore();
  expect(states.at(-1)?.status).toBe('retry');
  expect(await store.read()).toBeTruthy();
  missing = false;
  await auth.restore();
  expect(states.at(-1)?.status).toBe('signedOut');
  expect(await store.read()).toBeNull();
});

test('4 retry failed zinc creation even when the identity already has a name', async () => {
  const { auth, device, states, store } = fixture();
  const request = device.request;
  let creates = 0;
  device.request = async (...args) => {
    if (args[0].endsWith('/Me/All')) return response({}, 404);
    if (args[0].endsWith('/User')) {
      creates++;
      return creates === 1 ? response({}, 503) : response({ username: 'Ada' });
    }
    return request(...args);
  };
  await auth.restore();
  await auth.signIn('google', ask);
  expect(states.at(-1)?.status).toBe('retry');
  await auth.restore();
  expect(creates).toBe(2);
  expect(JSON.parse((await store.read()) ?? '{}').provisioned).toBe(true);
  expect(states.at(-1)?.status).toBe('signedIn');
});

test('5 revoke and retry deletion after a locked store', async () => {
  const { auth, store, revoked } = fixture();
  await auth.restore();
  await auth.signIn('google', ask);
  const clear = store.clear;
  let attempts = 0;
  store.clear = async () => {
    if (++attempts === 1) throw new Error('locked');
    await clear();
  };
  await auth.signOut();
  expect(revoked).toEqual(['rotated']);
  expect(attempts).toBe(2);
  expect(await store.read()).toBeNull();
});

test.each(['issuer', 'audience', 'expiry', 'algorithm'] as const)(
  '6 reject a valid signature with wrong %s',
  async failure => {
    const { auth, device, states, store } = fixture();
    const request = device.request;
    device.request = async (...args) => {
      const result = await request(...args);
      if (!args[0].endsWith('/token')) return result;
      const data = JSON.parse(result.body);
      const payload = claims(data.id_token.split('.')[1]);
      if (failure === 'issuer') payload.iss = 'https://other.invalid';
      if (failure === 'audience') payload.aud = 'another';
      if (failure === 'expiry') payload.exp = 1;
      data.id_token = jwt(payload, failure === 'algorithm' ? 'ES256' : 'ES384');
      return response(data);
    };
    await auth.restore();
    await auth.signIn('google', ask);
    expect(states.at(-1)?.status).toBe('failed');
    expect(await store.read()).toBeNull();
  },
);

test('6 wrong Apple state with correct nonce stops before social verification', async () => {
  const { auth, device, requests, states } = fixture();
  device.apple = async nonce => ({ state: 'wrong', token: jwt({ nonce }), code: 'code' });
  await auth.restore();
  await auth.signIn('apple', ask);
  expect(states.at(-1)?.status).toBe('failed');
  expect(requests.some(path => path.endsWith('/verify'))).toBe(false);
});

test('6 no request or cookie reaches a foreign host', async () => {
  const { device, requests } = fixture();
  const api = new Logto(device);
  api.cookie('interaction', 'fake');
  await expect(api.send('https://elsewhere.invalid/finish')).rejects.toThrow();
  expect(requests).toHaveLength(0);
});

test('6 simultaneous restores spend the same grant once', async () => {
  const { auth, grants, states } = await expiredSession();
  await Promise.all([auth.restore(), auth.restore()]);
  expect(grants).toEqual(['old']);
  expect(states.at(-1)?.status).toBe('signedIn');
});

async function inFlight() {
  const f = await expiredSession();
  const request = f.device.request;
  const started = Promise.withResolvers<void>();
  const resume = Promise.withResolvers<void>();
  f.device.request = async (...args) => {
    if (args[0].endsWith('/token')) {
      started.resolve();
      await resume.promise;
    }
    return request(...args);
  };
  const refresh = f.auth.restore();
  await started.promise;
  return { ...f, refresh, resume };
}

test('7 a tap during sign-out waits then starts a new sign-in', async () => {
  const { auth, refresh, resume, states } = await inFlight();
  const cleanup = auth.signOut();
  const login = auth.signIn('google', ask);
  resume.resolve();
  await Promise.all([cleanup, refresh, login]);
  expect(states.at(-1)?.status).toBe('signedIn');
});

test('8 sign-out revokes the newest grant after a pending rotation', async () => {
  const { auth, refresh, resume, revoked, store } = await inFlight();
  const cleanup = auth.signOut();
  // Let storage deletion and discovery run while the grant is still blocked.
  await Bun.sleep(0);
  const earlyRevocations = revoked.length;
  resume.resolve();
  await Promise.all([cleanup, refresh]);
  expect(earlyRevocations).toBe(0);
  expect(revoked).toEqual(['rotated']);
  expect(await store.read()).toBeNull();
});

test('9 Apple code survives a zinc failure in memory only', async () => {
  const { auth, device, requests, store, states } = fixture();
  const request = device.request;
  let failed = true;
  device.request = async (...args) => {
    if (args[0].endsWith('/Me/All') && failed) throw new Error('offline');
    return request(...args);
  };
  await auth.restore();
  await auth.signIn('apple', ask);
  expect(await store.read()).not.toContain('apple-code');
  failed = false;
  await auth.restore();
  expect(requests.filter(path => path.endsWith('/Apple'))).toHaveLength(1);
  expect(states.at(-1)?.status).toBe('signedIn');
});

test('10 unreadable saved JSON returns to sign-in', async () => {
  const { auth, store, states } = fixture();
  await store.save('{');
  await auth.restore();
  expect(states.at(-1)?.status).toBe('signedOut');
  expect(await store.read()).toBeNull();
});

test.each(['request.message_rate_limited', 'session.verification_blocked_too_many_attempts'])(
  '11 show %s at the email step',
  async code => {
    const { auth, device } = fixture();
    const request = device.request;
    device.request = async (...args) =>
      args[0].endsWith('/verification-code') ? response({ code }, 429) : request(...args);
    const messages: string[] = [];
    await auth.restore();
    await auth.signIn('email', async prompt => {
      if (prompt.message) {
        messages.push(prompt.message);
        throw new Error('end');
      }
      return 'test@example.invalid';
    });
    expect(messages[0]).toMatch(/Too many/);
  },
);

test.each(['email', 'code', 'username'])('12 retry the %s step after a dropped connection', async step => {
  const { auth, device, states, setup } = fixture();
  setup.newUser = true;
  const request = device.request;
  const endpoint = { email: '/verification-code', code: '/verification-code/verify', username: '/profile' }[step] ?? '';
  let failed = false;
  device.request = async (...args) => {
    if (!failed && args[0].endsWith(endpoint)) {
      failed = true;
      throw new Error('offline');
    }
    return request(...args);
  };
  const messages: string[] = [];
  await auth.restore();
  await auth.signIn('email', async prompt => {
    if (prompt.message) messages.push(prompt.message);
    return prompt.kind === 'email' ? 'test@example.invalid' : prompt.kind === 'code' ? '123456' : 'Ada_2';
  });
  expect(messages[0]).toMatch(/offline/i);
  expect(states.at(-1)?.status).toBe('signedIn');
});

test('13 rejection on the first grant shows a failure', async () => {
  const { auth, states, setup, store } = fixture();
  setup.expired = true;
  await auth.restore();
  await auth.signIn('google', ask);
  expect(states.at(-1)?.status).toBe('failed');
  expect(await store.read()).toBeNull();
});

test('renew the zinc access token once on a 401', async () => {
  const { auth, device, grants, states } = fixture();
  const request = device.request;
  const headers: string[] = [];
  device.request = async (...args) => {
    if (args[0].endsWith('/Me/All')) {
      headers.push(args[2].Authorization);
      if (headers.length === 1) return response({}, 401);
    }
    const result = await request(...args);
    if (args[0].endsWith('/token') && grants.length === 2)
      return response({ ...JSON.parse(result.body), access_token: 'renewed' });
    return result;
  };
  await auth.restore();
  await auth.signIn('google', ask);
  expect(headers).toEqual(['Bearer access', 'Bearer renewed']);
  expect(states.at(-1)?.status).toBe('signedIn');
});

test('the Apple code expires after five minutes even if zinc is still down', async () => {
  const { auth, device, requests } = fixture();
  const request = device.request;
  let fail = true;
  device.request = async (...args) => {
    if (fail && args[0].endsWith('/Me/All')) return response({}, 503);
    return request(...args);
  };
  const now = Date.now;
  try {
    await auth.restore();
    await auth.signIn('apple', ask);
    fail = false;
    Date.now = () => now() + 300001;
    await auth.restore();
    expect(requests.some(path => path.endsWith('/Apple'))).toBe(false);
  } finally {
    Date.now = now;
    await auth.signOut();
  }
});

test('code requests wait 30 then 60 seconds and changing the address starts over', async () => {
  const { auth, calls, states } = fixture();
  const now = Date.now;
  let clock = now();
  const waits: number[] = [];
  let emails = 0;
  try {
    Date.now = () => clock;
    await auth.restore();
    await auth.signIn('email', async prompt => {
      if (prompt.kind === 'email') return `user${++emails}@example.invalid`;
      waits.push((prompt.resendAt ?? 0) - clock);
      if (waits.length === 1) return '';
      if (waits.length === 2 || waits.length === 3) {
        clock = prompt.resendAt ?? clock;
        return '';
      }
      if (waits.length === 4) return 'change';
      return '123456';
    });
    expect(waits).toEqual([30000, 30000, 60000, 60000, 30000]);
    expect(calls.filter(call => call.interactionEvent === 'SignIn' && call.identifier)).toHaveLength(4);
    expect(states.at(-1)?.status).toBe('signedIn');
  } finally {
    Date.now = now;
  }
});

test('offline start has a separate connection message state', async () => {
  const { auth, setup, states } = fixture();
  await auth.restore();
  setup.offline = true;
  await auth.signIn('google', ask);
  expect(states.at(-1)).toEqual({ status: 'failed', offline: true });
});

test('a locked keychain offers a fresh sign-in after retry fails', async () => {
  const { auth, store, states } = fixture();
  store.read = async () => {
    throw new Error('locked');
  };
  await auth.restore();
  expect(states.at(-1)?.status).toBe('retry');
  await auth.signOut();
  expect(states.at(-1)?.status).toBe('signedOut');
  await auth.signIn('google', ask);
  expect(states.at(-1)?.status).toBe('signedIn');
});

test('rate limit and lock messages stay on the code screen', async () => {
  const { auth, device } = fixture();
  const request = device.request;
  let count = 0;
  device.request = async (...args) => {
    if (args[0].endsWith('/verification-code/verify')) {
      count++;
      if (count === 1) return response({ code: 'session.verification_blocked_too_many_attempts' }, 429);
    }
    return request(...args);
  };
  const messages: string[] = [];
  await auth.restore();
  await auth.signIn('email', async prompt => {
    if (prompt.message) messages.push(prompt.message);
    return prompt.kind === 'email' ? 'test@example.invalid' : '123456';
  });
  expect(messages).toEqual(['Too many attempts. Try again in an hour.']);
});

test('foreground refresh keeps Today offline and signs out on a refused grant', async () => {
  const { auth, states, store, setup } = fixture();
  await auth.restore();
  await auth.signIn('google', ask);
  const current = JSON.parse((await store.read()) ?? '{}');
  await store.save(JSON.stringify({ ...current, expires: 0 }));
  setup.offline = true;
  await auth.restore();
  expect(states.at(-1)).toEqual({ status: 'signedIn', name: 'Ada' });
  expect(await store.read()).toBeTruthy();
  setup.offline = false;
  setup.expired = true;
  await auth.restore();
  expect(states.at(-1)?.status).toBe('signedOut');
});

test.each([false, true])('retry identification after an accepted email code (registering %p)', async registering => {
  const { auth, device, states, requests, setup } = fixture();
  setup.newUser = registering;
  const request = device.request;
  let lost = false;
  const ids: string[] = [];
  device.request = async (...args) => {
    if (args[0].endsWith('/identification')) {
      const { verificationId } = JSON.parse(args[3] ?? '{}');
      if (verificationId) {
        ids.push(verificationId);
        if (!lost && (!registering || ids.length === 2)) {
          lost = true;
          throw new Error('offline');
        }
      }
    }
    return request(...args);
  };
  const messages: string[] = [];
  await auth.restore();
  await auth.signIn('email', async prompt => {
    if (prompt.message) {
      expect(prompt.kind).toBe('retry');
      messages.push(prompt.message);
    }
    if (prompt.kind === 'email') return 'user@example.invalid';
    if (prompt.kind === 'username') return 'Ada_2';
    return '123456';
  });
  expect(messages).toEqual([expect.stringMatching(/offline/i)]);
  expect(ids).toEqual(registering ? ['verified', 'verified', 'verified'] : ['verified', 'verified']);
  expect(requests.filter(path => path.endsWith('/verification-code/verify'))).toHaveLength(1);
  expect(states.at(-1)?.status).toBe('signedIn');
});

test('Apple sign-in and timing complete while the zinc upload is pending', async () => {
  const { auth, states, device, timings } = fixture();
  const request = device.request;
  const started = Promise.withResolvers<void>();
  const release = Promise.withResolvers<void>();
  device.request = async (...args) => {
    if (args[0].endsWith('/Me/Apple')) {
      started.resolve();
      await release.promise;
    }
    return request(...args);
  };
  await auth.restore();
  const login = auth.signIn('apple', ask);
  await started.promise;
  await Bun.sleep(0);
  const beforeUpload = states.at(-1)?.status;
  const measured = timings.length;
  release.resolve();
  await login;
  expect(beforeUpload).toBe('signedIn');
  expect(measured).toBe(1);
});

test('a concurrent user creation at zinc counts as provisioned', async () => {
  const { auth, states, device, store } = fixture();
  const request = device.request;
  device.request = async (...args) => {
    if (args[0].endsWith('/Me/All')) return response({}, 404);
    if (args[0].endsWith('/User')) return response({}, 409);
    return request(...args);
  };
  await auth.restore();
  await auth.signIn('google', ask);
  expect(states.at(-1)).toEqual({ status: 'signedIn', name: 'Ada' });
  expect(JSON.parse((await store.read()) ?? '{}').provisioned).toBe(true);
});
test('concurrent refused requests share one refresh and respect the cooldown', async () => {
  const { auth, grants } = fixture();
  await auth.restore();
  await auth.signIn('google', ask);
  expect(auth.claims()?.sub).toBe('user');
  expect(await Promise.all([auth.zincAccessToken('access'), auth.zincAccessToken('access')])).toEqual([
    'access',
    'access',
  ]);
  expect(await auth.zincAccessToken('access')).toBe('access');
  expect(grants).toHaveLength(2);
  await auth.signOut();
  expect(auth.claims()).toBeNull();
  expect(await auth.zincAccessToken()).toBeNull();
});
test('a refused grant during a zinc call ends the local session', async () => {
  const { auth, setup, store } = fixture();
  await auth.restore();
  await auth.signIn('google', ask);
  setup.expired = true;
  expect(await auth.zincAccessToken('access')).toBeNull();
  expect(auth.status).toBe('signedOut');
  expect(await store.read()).toBeNull();
});
test('Apple confirmation asks for no profile and returns the one-use code', async () => {
  const { auth, device } = fixture();
  device.apple = async (_, state, scopes) => {
    expect(scopes).toBeFalse();
    return { state, token: 'test', code: 'confirmation' };
  };
  expect(await auth.confirmApple()).toBe('confirmation');
  device.apple = async () => null;
  expect(await auth.confirmApple()).toBeNull();
});
test('the sign-out screen receives its notice only once', async () => {
  const { auth } = fixture();
  await auth.restore();
  await auth.signIn('google', ask);
  auth.signedOutNotice = 'Account deleted.';
  await auth.signOut();
  expect(auth.takeSignedOutNotice()).toBe('Account deleted.');
  expect(auth.takeSignedOutNotice()).toBeNull();
});
