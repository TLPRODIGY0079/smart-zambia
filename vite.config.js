import { defineConfig } from 'vite';
import legacy from '@vitejs/plugin-legacy';
import { resolve } from 'node:path';
import { cpSync, mkdirSync } from 'node:fs';

export default defineConfig({
  plugins: [
    legacy({
      targets: ['defaults', 'not IE 11']
    }),
    {
      name: 'copy-static-source-directories',
      closeBundle() {
        const output = resolve('smart-zambia-frontend/dist');
        for (const directory of ['js', 'css', 'assets']) {
          const source = resolve('smart-zambia-frontend', directory);
          const destination = resolve(output, directory);
          mkdirSync(destination, { recursive: true });
          cpSync(source, destination, { recursive: true, force: true });
        }
      }
    }
  ],
  // The application is served from this directory while dependencies remain
  // installed at the repository root for Netlify builds.
  root: 'smart-zambia-frontend',
  envDir: '..',
  publicDir: 'public',
  build: {
    outDir: 'dist',
    emptyOutDir: true,
    assetsDir: 'assets',
    sourcemap: true,
    minify: 'esbuild',
    // Emit all public HTML pages. Vite otherwise builds only index.html,
    // causing Netlify's SPA fallback to return index.html for /login.html
    // and the admin routes instead of their intended pages.
    rollupOptions: {
      input: {
        main: resolve('smart-zambia-frontend/index.html'),
        login: resolve('smart-zambia-frontend/login.html'),
        auth: resolve('smart-zambia-frontend/auth.html'),
        admin: resolve('smart-zambia-frontend/admin.html'),
        civicAdmin: resolve('smart-zambia-frontend/civic-admin.html'),
        superadmin: resolve('smart-zambia-frontend/superadmin.html'),
        tourMarketplace: resolve('smart-zambia-frontend/tour-marketplace.html'),
        guideDashboard: resolve('smart-zambia-frontend/guide-dashboard.html'),
        tourOperations: resolve('smart-zambia-frontend/tour-operations.html')
      },
      output: {
        manualChunks: {
          supabase: ['@supabase/supabase-js']
        }
      }
    }
  },
  server: {
    port: 8000,
    host: true,
    open: true
  }
});
