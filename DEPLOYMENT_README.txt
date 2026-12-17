NEXT STEPS

1. Finish implementing all admin modules and update the consent form to the final approved version.
2. Install dependencies: npm install
3. Configure .env using the Supabase project URL and anon/publishable key. Never put the Supabase service-role key in frontend env.
4. Apply SQL migrations to Supabase and configure admin role/RLS.
5. Test locally: npm run dev
6. Verify production build: npm run build
7. Push project to GitHub.
8. Import GitHub repository into Vercel.
9. Set Vercel environment variables: VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY.
10. Deploy only after build and security tests pass.

Current state: deployment preparation only, not production-ready.
