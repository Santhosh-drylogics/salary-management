/// <reference types="vitest/config" />
import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

export default defineConfig({
  plugins: [react()],
  build: {
    // The shared vendor chunk (React + MUI + router, ~180 kB gzip) is loaded once;
    // pages are code-split in App.tsx. Fine for a local app.
    chunkSizeWarningLimit: 650,
  },
  server: {
    // In Docker the API is reachable as http://backend:3000.
    proxy: { '/api': process.env.API_PROXY_TARGET ?? 'http://localhost:3000' },
  },
  test: {
    environment: 'jsdom',
    setupFiles: ['./src/test/setup.ts'],
    globals: false,
  },
})
