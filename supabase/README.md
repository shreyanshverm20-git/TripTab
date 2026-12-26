# TripTab Supabase Setup

## 1. Run Migrations in Order
Open your Supabase project → **SQL Editor**, and run these files in exact order:

1. `supabase/migrations/001_initial_schema.sql`
2. `supabase/migrations/002_rpc_functions.sql`

> Auto-Bills is strictly local-only in v1 and has no tables or foreign keys in Supabase.

## 2. Enable Anonymous Sign-Ins
In Supabase Dashboard → **Authentication** → **Providers** → **Anonymous Sign-Ins**: turn it **ON** and save.

## 3. Smoke Check
Run this query in the SQL Editor after both migrations succeed:

```sql
select
  public.check_username_available('admin') as admin_reserved_should_be_false,
  public.check_username_available('rahul_07') as valid_name_should_be_true;
```

Expected: `admin_reserved_should_be_false = false`, `valid_name_should_be_true = true`.

## 4. Secrets Reminder
Never commit `service_role` keys, database passwords, or `.env` files to Git.
Only the public project URL and `anon` / publishable key belong in client config.
