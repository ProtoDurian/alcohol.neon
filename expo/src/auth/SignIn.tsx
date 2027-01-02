import { useEffect, useState } from 'react';
import { AppState } from 'react-native';
import { device, store } from './device';
import type { Ask, Prompt } from './experience';
import { Cancelled } from './logto';
import { Auth, type State } from './session';

type Question = Prompt & { keepDraft: (value: string) => void; answer: (value: string) => void; cancel: () => void };
export function useAuth() {
  const [state, setState] = useState<State>({ status: 'loading' });
  const [question, setQuestion] = useState<Question>();
  const [checking, setChecking] = useState<Question>();
  const [cheering, setCheering] = useState(false);
  const [timings, setTimings] = useState<string[]>([]);
  const [auth] = useState(
    () =>
      new Auth(device, store, setState, entry =>
        setTimings(previous => [`${entry.method}   ${entry.ms} ms`, ...previous].slice(0, 5)),
      ),
  );
  useEffect(() => {
    void auth.restore();
    const listener = AppState.addEventListener('change', next => {
      if (next === 'active') void auth.restore();
    });
    return () => listener.remove();
  }, [auth]);
  useEffect(() => {
    if (!cheering) return;
    const timer = setTimeout(() => setCheering(false), 300);
    return () => clearTimeout(timer);
  }, [cheering]);
  useEffect(() => {
    if (state.status !== 'busy' && !cheering) setChecking(undefined);
  }, [state.status, cheering]);
  const ask: Ask = (prompt: Prompt) =>
    new Promise<string>((resolve, reject) => {
      setChecking(undefined);
      setCheering(false);
      const next: Question = {
        ...prompt,
        keepDraft: value => {
          if (prompt.account) void auth.nativeStore.saveDraft(prompt.account, value);
        },
        answer: value => {
          if (prompt.kind === 'code' && /^[0-9]{6}$/.test(value)) setChecking(next);
          setQuestion(undefined);
          resolve(value);
        },
        cancel: () => {
          if (prompt.kind === 'email' || prompt.kind === 'code') void auth.nativeStore.saveEmailDraft(null);
          setQuestion(undefined);
          reject(new Cancelled());
        },
      };
      setQuestion(next);
    });
  ask.onCodeVerified = () => setCheering(true);
  return { state, question, checking, cheering, timings, auth, ask };
}
