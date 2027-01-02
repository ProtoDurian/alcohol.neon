import { AppConfig } from '../config/appConfig';
import {
  ApiError,
  Cancelled,
  claims,
  type Logto,
  logto,
  type Method,
  Offline,
  offlineText,
  Rejected,
  redirect,
} from './logto';
import type { NativeSignInStore } from './nativeStore';
import { usernameProblem } from './usernameRules';

export type Prompt = {
  draft?: string;
  account?: string;
  kind: 'email' | 'username' | 'code' | 'retry';
  email?: string;
  linking?: boolean;
  message?: string;
  resendAt?: number;
  unsent?: boolean;
};
export type Ask = ((prompt: Prompt) => Promise<string>) & { onCodeVerified?: () => void };
const path = '/api/experience';
const errors: Record<string, string> = {
  'verification_code.code_mismatch': 'Wrong code.',
  'verification_code.expired': 'That code expired. Send a new one.',
  'verification_code.exceed_max_try': 'Too many tries. Send a new code.',
  'user.username_already_in_use': 'That username is taken.',
  'request.message_rate_limited': 'Too many codes. Try again later.',
  'connector.rate_limit_exceeded': 'Too many codes. Try again later.',
  'session.verification_blocked_too_many_attempts': 'Too many attempts. Try again in an hour.',
};
function is(error: unknown, code: string): error is ApiError {
  return error instanceof ApiError && error.code === code;
}
function unverifiedEmail(token: string) {
  const { email, email_verified, is_private_email } = claims(token.split('.')[1]);
  if (
    typeof email !== 'string' ||
    email_verified === true ||
    email_verified === 'true' ||
    is_private_email === true ||
    is_private_email === 'true' ||
    email.toLowerCase().endsWith('@privaterelay.appleid.com')
  )
    return undefined;
  return email;
}

export class Experience {
  private linkNotice: string | null = null;
  constructor(
    private logto: Logto,
    private ask: Ask,
    private store?: NativeSignInStore,
  ) {}
  private post(route: string, data?: object) {
    return this.logto.api(path + route, 'POST', data);
  }
  private identify(verificationId?: string, linkSocialIdentity?: boolean) {
    return this.post('/identification', { verificationId, linkSocialIdentity });
  }
  private async identifyEmail(verificationId: string) {
    // Logto has consumed the code. Retry only identification with its verified ID.
    while (true) {
      try {
        await this.identify(verificationId);
        return;
      } catch (error) {
        if (!(error instanceof Offline)) throw error;
        await this.ask({ kind: 'retry', message: offlineText });
      }
    }
  }
  private async register(verificationId: string, email = false, account?: string) {
    await this.logto.api(`${path}/interaction-event`, 'PUT', { interactionEvent: 'Register' });
    try {
      if (email) await this.identifyEmail(verificationId);
      else await this.identify(verificationId);
      return;
    } catch (error) {
      if (!is(error, 'user.missing_profile') || !error.data?.missingProfile?.includes('username')) throw error;
    }
    let message: string | undefined;
    while (true) {
      const value = await this.ask({
        kind: 'username',
        message,
        account,
        draft: account ? await this.store?.draft(account) : undefined,
      });
      const problem = usernameProblem(value);
      if (!value || problem) {
        message = problem ?? 'Use at least 3 characters.';
        continue;
      }
      try {
        await this.post('/profile', { type: 'username', value });
        await this.identify();
        if (account) void this.store?.saveDraft(account, '');
        return;
      } catch (error) {
        if (error instanceof Offline) message = offlineText;
        else if (is(error, 'user.username_already_in_use')) message = errors[error.code];
        else throw error;
      }
    }
  }
  private async email(link?: string) {
    let email = link;
    let message: string | undefined;
    const route = '/verification/verification-code';
    let sends = 0;
    let resendAt = 0;
    let verificationId: string | undefined;
    while (true) {
      email ??= (
        await this.ask({ kind: 'email', message, draft: (await this.store?.emailDraft()) ?? undefined })
      ).trim();
      const identifier = { type: 'email', value: email };
      try {
        const sent = await this.post(route, { identifier, interactionEvent: 'SignIn' });
        verificationId = sent.verificationId;
        if (!link) void this.store?.saveEmailDraft(email);
        resendAt = Date.now() + (sends++ === 0 ? 30000 : 60000);
        message = undefined;
      } catch (error) {
        if (error instanceof Offline) message = offlineText;
        else if (error instanceof ApiError && errors[error.code]) message = errors[error.code];
        else if (error instanceof ApiError && error.code?.startsWith('guard.')) message = 'Check your email address.';
        else throw error;
        if (!link && !verificationId) {
          email = undefined;
          continue;
        }
      }
      while (true) {
        const code = await this.ask({
          kind: 'code',
          email,
          linking: !!link,
          message,
          resendAt,
          unsent: !verificationId,
        });
        if (code === 'change' && !link) {
          email = undefined;
          void this.store?.saveEmailDraft(null);
          message = undefined;
          verificationId = undefined;
          sends = 0;
          break;
        }
        if (!code) {
          if (Date.now() >= resendAt) break;
          continue;
        }
        if (!verificationId) continue;
        let verified: string;
        try {
          const result = await this.post(`${route}/verify`, { identifier, verificationId, code });
          verified = result.verificationId;
          this.ask.onCodeVerified?.();
          if (!link) void this.store?.saveEmailDraft(null);
        } catch (error) {
          if (error instanceof Offline) message = offlineText;
          else if (error instanceof ApiError && errors[error.code]) {
            message = errors[error.code];
            if (error.code === 'verification_code.expired' || error.code === 'verification_code.exceed_max_try')
              resendAt = 0;
          } else if (error instanceof ApiError && error.code?.startsWith('verification_code.'))
            message = 'Send a new code.';
          else throw error;
          continue;
        }
        try {
          await this.identifyEmail(verified);
          return true;
        } catch (error) {
          if (!is(error, 'user.user_not_exist')) throw error;
          if (!link) await this.register(verified, true, `email:${email}`);
          return false;
        }
      }
    }
  }
  private async social(method: 'apple' | 'google') {
    const device = this.logto.device;
    const connector = AppConfig.current.socialConnectorIds[method];
    const route = `/verification/social/${connector}`;
    let token: string;
    let appleCode: { code: string; expires: number } | undefined;
    let verificationId: string | undefined;
    let connectorData: object;
    if (method === 'apple') {
      const state = await device.random();
      const authorization = await this.post(`${route}/authorization-uri`, { state, redirectUri: redirect });
      verificationId = authorization.verificationId;
      const nonce = new URL(authorization.authorizationUri).searchParams.get('nonce');
      if (!nonce) throw new Rejected();
      const apple = await device.apple?.(nonce, state);
      if (!apple) throw new Cancelled();
      token = apple.token;
      if (apple.state !== state || claims(token.split('.')[1]).nonce !== nonce) throw new Rejected();
      appleCode = { code: apple.code, expires: Date.now() + 300000 };
      const name = { firstName: apple.firstName, lastName: apple.lastName };
      connectorData = { id_token: token, user: name.firstName || name.lastName ? JSON.stringify({ name }) : undefined };
    } else {
      const google = await device.google?.();
      if (!google) throw new Cancelled();
      token = google;
      const csrf = await device.random();
      this.logto.cookie('g_csrf_token', csrf);
      connectorData = { credential: token, g_csrf_token: csrf };
    }
    const verified = await this.post(`${route}/verify`, { connectorData, verificationId });
    const id = verified.verificationId;
    try {
      await this.identify(id);
    } catch (error) {
      if (!is(error, 'user.identity_not_exist')) throw error;
      const email = unverifiedEmail(token);
      if (error.data?.relatedUser != null) {
        await this.logto.api(`${path}/interaction-event`, 'PUT', { interactionEvent: 'SignIn' });
        await this.identify(id, true);
        this.linkNotice = `Signed in to your existing account with ${method === 'apple' ? 'Apple' : 'Google'}.`;
      } else if (email && (await this.email(email))) {
        await this.post('/profile', { type: 'social', verificationId: id });
        this.linkNotice = `${method === 'apple' ? 'Apple' : 'Google'} is linked to your account.`;
      } else {
        await this.register(id, false, `${method}:${claims(token.split('.')[1]).sub}`);
      }
    }
    return appleCode;
  }
  async run(method: Method, url: string) {
    await this.logto.send(url);
    await this.logto.api(path, 'PUT', { interactionEvent: 'SignIn' });
    let appleCode: { code: string; expires: number } | undefined;
    if (method === 'email') await this.email();
    else appleCode = await this.social(method);
    const { redirectTo } = await this.post('/submit');
    let next = new URL(redirectTo, logto);
    for (let i = 0; i < 12; i++) {
      if (next.href.startsWith(`${redirect}?`)) return { callback: next.href, appleCode, linkNotice: this.linkNotice };
      const result = await this.logto.send(next.href);
      if (result.status >= 300 && result.status < 400 && result.location) next = new URL(result.location, next);
      else if (next.pathname.endsWith('/consent')) {
        const consent = await this.logto.api('/api/interaction/consent', 'POST');
        next = new URL(consent.redirectTo, logto);
      } else throw new Rejected();
    }
    throw new Rejected();
  }
}
