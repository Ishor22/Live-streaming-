import { z } from 'zod';

export const email = z.string().trim().toLowerCase().max(254).pipe(z.email());
export const password = z.string().min(8, 'Use at least 8 characters').max(128);
export const username = z
  .string().trim().toLowerCase()
  .regex(/^[a-z0-9_.]{3,24}$/, 'Use 3–24 letters, numbers, dots or underscores');
export const displayName = z.string().trim().min(1).max(50);
export const imageBase64 = z.string().min(1).max(400_100);
