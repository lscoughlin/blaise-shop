import { IHttpMethod } from '../types';

export const url = (path: string): string => `/${path.replace(/^\/+/, '')}`;

/**
 * path: relative PATH without host and port (i.e. '/api/123')
 * data: object that will be passed as request body
 * onSuccess: receives the HTTP status and parsed response, including error statuses.
 */
export const submitForm = (method: IHttpMethod, path: string, data: any, onSuccess: (status: number, response: any) => void) => {
  const requestUrl = url(path);

  const fetchParams = {
    method: method,
    headers: {
      'Accept': 'application/json',
      'Content-Type': 'application/json'
    },
    body: JSON.stringify(data)
  };

  console.log('Submitting to ' + method + ' ' + requestUrl);
  return fetch(requestUrl, fetchParams).then(async response => {
    if (response.status === 204) return onSuccess(response.status, {});
    const text = await response.text();
    return onSuccess(response.status, text ? JSON.parse(text) : { fieldErrors: {} });
  });
};
