import { defineConfig } from 'vite';
import legacy from '@vitejs/plugin-legacy';

export default defineConfig({
  plugins: [
    legacy({
      targets: ['defaults', 'not IE 11']
    })
  ],

  // The application lives in this folder; Netlify builds from the repository root.
  root: 'smart-zambia-frontend',

  // This project keeps its static assets alongside index.html rather than in /public.
  publicDir: false,

  build: {
    // Vite resolves outDir relative to root, so this produces
    // smart-zambia-frontend/dist as configured in the root netlify.toml.
    outDir: 'dist',
    assetsDir: 'assets',
    sourcemap: true,
    minify: 'terser',
    rollupOptions: {
      output: {
        manualChunks: {
          // Leaflet is loaded by the page from its existing CDN script,
          // not installed as an npm dependency. Do not ask Rollup to resolve it.
          supabase: ['@supabase/supabase-js']
        }
      }
    }
  },

  server: {
    port: 8000,
    host: true,
    open: true
  },

  define: {
    'import.meta.env.VITE_SUPABASE_URL': JSON.stringify(process.env.VITE_SUPABASE_URL),
    'import.meta.env.VITE_SUPABASE_ANON_KEY': JSON.stringify(process.env.VITE_SUPABASE_ANON_KEY)
  }
});
