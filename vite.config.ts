import { defineConfig, loadEnv, type ProxyOptions } from 'vite';
import react from '@vitejs/plugin-react';

// Same-origin /api/v4 proxy, mirroring the nginx one, for GitLab hosts that block CORS preflights.
function gitlabProxy(target: string | undefined): Record<string, ProxyOptions> | undefined {
  if (!target) return undefined;
  return { '/api/v4': { target, changeOrigin: true } };
}

export default defineConfig(({ mode }) => {
  const proxy = gitlabProxy(loadEnv(mode, '.', 'VITE_').VITE_GITLAB_PROXY_HOST);
  return {
    plugins: [react()],
    server: {
      port: 5173,
      // Bind only to loopback — prevents accidental exposure on shared networks.
      // Set host: '0.0.0.0' explicitly if remote access is required.
      host: 'localhost',
      proxy,
    },
    preview: {
      port: 4173,
      host: 'localhost',
      proxy,
    },
    build: {
      sourcemap: false,
      rollupOptions: {
        output: {
          manualChunks(id) {
            if (id.includes('node_modules/react') || id.includes('node_modules/react-dom') || id.includes('node_modules/react-router-dom')) {
              return 'vendor';
            }
            if (id.includes('node_modules/@tanstack')) {
              return 'query';
            }
            if (id.includes('node_modules/lucide-react') || id.includes('node_modules/recharts')) {
              return 'ui';
            }
          },
        },
      },
    },
  };
});
