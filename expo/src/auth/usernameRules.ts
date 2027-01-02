export function usernameProblem(name: string) {
  if (!name) return null;
  if (/^[0-9]/.test(name)) return 'Start with a letter or _.';
  if (/[^A-Za-z0-9_]/.test(name)) return 'Use letters, numbers or _ only.';
  if (name.length > 20) return 'Use 20 characters or fewer.';
  if (name.length < 3) return 'Use at least 3 characters.';
  return null;
}
export const isValidUsername = (name: string) => !!name && !usernameProblem(name);
