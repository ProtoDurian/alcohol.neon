export const messages = {
  connected: 'Strava is connected.',
  denied: 'Strava wasn’t connected: you cancelled or declined access.',
  scope_missing:
    'Strava wasn’t connected: allow LazyTax to see your activities (including private ones) and try again.',
  athlete_taken: 'That Strava account is already connected to another LazyTax account.',
  expired: 'The Strava sign-in took too long. Please try again.',
  error: 'Something went wrong connecting Strava. Please try again.',
};
export function stravaResultFromUri(link: string, scheme: string): keyof typeof messages | null {
  const match = /^([^:]+):\/\/strava(?:\/[^?#]*)?(?:\?([^#]*))?(?:#.*)?$/i.exec(link);
  if (!match || match[1].toLowerCase() !== scheme.toLowerCase()) return null;
  const result = new URLSearchParams(match[2]).get('result');
  return result && Object.hasOwn(messages, result) ? (result as keyof typeof messages) : 'error';
}
