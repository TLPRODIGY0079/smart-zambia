# Smart Zambia Supabase Backend Setup Guide

## Quick Setup Instructions

### 1. Prerequisites
- Active Supabase project (you mentioned you've connected Vercel and Supabase)
- Supabase project URL and anon key (already in your `.env` file)
- Access to Supabase SQL Editor

### 2. Execute SQL Files in Order

Run these SQL files in your Supabase SQL Editor (https://app.supabase.com/project/_/sql) in this exact order:

#### Step 1: Main Schema
```bash
# Copy and paste the contents of supabase_complete_setup.sql
# This creates all 17 tables and indexes
```

#### Step 2: RLS Policies
```bash
# Copy and paste the contents of supabase_rls_policies.sql
# This enables security policies for all tables
```

#### Step 3: Functions & Triggers
```bash
# Copy and paste the contents of supabase_functions_triggers.sql
# This creates automated functions for XP, streaks, etc.
```

#### Step 4: Sample Data (Optional)
```bash
# Copy and paste the contents of supabase_sample_data.sql
# This adds sample destinations and achievements
```

### 3. Configure Supabase Authentication

1. Go to your Supabase project dashboard
2. Navigate to **Authentication > Providers**
3. Enable and configure:
   - **Email**: Enable email/password authentication
   - **Google**: Set up Google OAuth (if using social login)
   - **Facebook**: Set up Facebook OAuth (if using social login)

### 4. Set Up Storage (Optional but Recommended)

1. Navigate to **Storage** in Supabase dashboard
2. Create buckets:
   - `avatars` - for user profile pictures
   - `destinations` - for destination images
   - `documents` - for tour guide verification documents
3. Set bucket policies to allow public reading for avatars and destinations

### 5. Configure Environment Variables

Your `.env` file should look like this (already fixed):
```env
DB_HOST=localhost
DB_PORT=5432
DB_NAME=smart_zambia
DB_USER=postgres
DB_PASSWORD=Prodigy0079
PORT=3001
VITE_SUPABASE_URL=https://dyhknpttwndnolwjrwxl.supabase.co
VITE_SUPABASE_ANON_KEY=sb_publishable_quSmWKU_s0-KJYGfc151bQ_q-tSNfii
```

### 6. Test the Connection

1. Start your development server:
```bash
npm run dev
```

2. Navigate to your auth page and test:
   - User registration
   - User login
   - Profile creation (automatic via trigger)

## Database Schema Overview

### Core Tables
- **profiles**: Extended user data with XP, levels, streaks
- **user_roles**: Four-tier role system (international_tourist, local_tourist, tour_guide, admin)
- **destinations**: Tourism destinations with dual pricing (USD/ZMW)

### Activity Tables
- **bookings**: Trip booking management
- **reviews**: User reviews with ratings
- **check_ins**: Daily check-ins with location verification
- **trip_plans**: Trip planner with sharing capabilities
- **favorites**: User favorites with collections

### Gamification Tables
- **achievements**: Achievement definitions
- **user_achievements**: User-unlocked achievements

### Communication Tables
- **notifications**: Real-time notifications
- **chat_messages**: Tour guide chat system

### Admin Tables
- **tour_guide_applications**: Tour guide verification
- **commissions**: Tour guide earnings tracking
- **civic_reports**: Civic engagement reports
- **admin_audit_log**: Admin action logging

## Security Features

### Row Level Security (RLS)
- All tables have RLS enabled
- Users can only access their own data
- Admins have full access
- Tour guides can access assigned bookings

### Automated Triggers
- **Profile Creation**: Automatically creates profile on user signup
- **XP Awards**: Automatically awards XP for check-ins
- **Streak Updates**: Automatically calculates login streaks
- **Achievement Unlocks**: Automatically unlocks achievements based on activity

### Role-Based Access
- **International Tourist**: Full access to booking, reviews, check-ins
- **Local Tourist**: Same as international + local pricing
- **Tour Guide**: Can manage assigned bookings + view commissions
- **Admin**: Full system access + audit logging

## Next Steps for Integration

### 1. Install Supabase Client
```bash
npm install @supabase/supabase-js
```

### 2. Update Frontend Integration
Your existing files are ready:
- `supabase/client.js` - Supabase client initialization
- `supabase/services.js` - All database service functions
- `smart-zambia-frontend/auth.html` - Authentication UI
- `smart-zambia-frontend/js/supabase-integration.js` - Frontend integration

### 3. Update Main Application
Replace localStorage calls with Supabase service calls in your main application files.

### 4. Test Authentication Flow
1. Navigate to `auth.html`
2. Test user registration
3. Verify profile is created automatically
4. Test role assignment
5. Test login functionality

## Troubleshooting

### Vercel Deployment Issues
- Make sure environment variables are set in Vercel dashboard
- The `.env` file is for local development only
- Vercel needs `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`

### SQL Execution Errors
- Run files in the exact order specified
- Check Supabase logs for specific error messages
- Make sure you have sufficient permissions in Supabase

### Authentication Issues
- Verify email provider is enabled in Supabase
- Check that redirect URLs are configured in Supabase Auth settings
- Ensure environment variables are correct

## Verification Queries

Run these in Supabase SQL Editor to verify setup:

```sql
-- Check all tables exist
SELECT table_name FROM information_schema.tables 
WHERE table_schema = 'public';

-- Check RLS is enabled
SELECT tablename, rowsecurity 
FROM pg_tables 
WHERE schemaname = 'public';

-- Check sample destinations
SELECT name, province, category, featured 
FROM destinations 
LIMIT 5;

-- Check achievements
SELECT code, name, xp_reward, badge_tier 
FROM achievements;
```

## Support Files

Your project already includes comprehensive documentation:
- `SUPABASE_MIGRATION_SUMMARY.md` - Complete migration details
- `supabase/SETUP_GUIDE.md` - Detailed setup instructions
- `supabase/schema.sql` - Original schema file
- `supabase/rls_policies.sql` - Original RLS policies

## API Integration

Once the database is set up, your Vercel deployment can interact with it through:
1. **Supabase Client** (Direct from frontend)
2. **Supabase Edge Functions** (For secure operations)
3. **Existing API** (Can be adapted to use Supabase as backend)

The SQL files I've created are complete and ready to use. Just copy them into your Supabase SQL Editor in the order specified!