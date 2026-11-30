import { createConsumer, type Consumer } from '@rails/actioncable';
import { api } from './api';

let consumer: Consumer | null = null;
let currentToken: string | null = null;

export const getCableConsumer = async (forceRefresh = false): Promise<Consumer> => {
  const token = await api.getGuestToken();

  if (consumer && currentToken === token && !forceRefresh) {
    return consumer;
  }

  if (consumer) {
    (consumer as any).disconnect?.();
    consumer = null;
  }

  currentToken = token;
  
  const apiUrl = new URL(import.meta.env.VITE_API_BASE_URL || '/api/v1', window.location.origin);
  const wsUrl = `${apiUrl.protocol === 'https:' ? 'wss:' : 'ws:'}//${apiUrl.host}/cable?token=${encodeURIComponent(token)}`;
  consumer = createConsumer(wsUrl);
  return consumer;
};

