import { createContext, useContext } from 'react';
import type { useAuth } from '../auth/SignIn';

export const Login = createContext<ReturnType<typeof useAuth> | null>(null);
export function useLogin() {
  const login = useContext(Login);
  if (!login) throw new Error('Missing login');
  return login;
}
