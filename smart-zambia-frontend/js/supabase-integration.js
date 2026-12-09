// Supabase Integration for Smart Zambia Frontend
// Supabase Auth is the source of truth for identity and session state.

import { supabase, authService, roleService, profileService } from '../../supabase/client.js';

window.supabaseState = {
  user: null,
  profile: null,
  roles: [],
  isAuthenticated: false,
  isLoading: true,
  error: null
};

function publishAuthState() {
  window.supabaseAuth.state = window.supabaseState;
  window.dispatchEvent(new CustomEvent('supabaseAuthChanged', {
    detail: window.supabaseState
  }));
}

async function loadUserContext(user) {
  if (!user) return;

  window.supabaseState.user = user;
  window.supabaseState.isAuthenticated = true;
  window.supabaseState.isLoading = true;
  window.supabaseState.error = null;
  publishAuthState();

  const [profileResult, rolesResult] = await Promise.allSettled([
    profileService.getProfile(user.id),
    roleService.getUserRoles(user.id)
  ]);

  window.supabaseState.profile =
    profileResult.status === 'fulfilled' ? profileResult.value : null;
  window.supabaseState.roles =
    rolesResult.status === 'fulfilled'
      ? rolesResult.value.map(item => item.role)
      : [];

  const failures = [profileResult, rolesResult]
    .filter(result => result.status === 'rejected')
    .map(result => result.reason?.message || 'Unable to load account data.');

  window.supabaseState.error = failures.length ? failures.join(' ') : null;
  window.supabaseState.isLoading = false;
  publishAuthState();
}

function clearAuthState() {
  window.supabaseState = {
    user: null,
    profile: null,
    roles: [],
    isAuthenticated: false,
    isLoading: false,
    error: null
  };
  publishAuthState();
}

async function initSupabaseAuth() {
  try {
    // Supabase emits INITIAL_SESSION after restoring the persisted session.
    authService.onAuthStateChange((event, session) => {
      if (session?.user) {
        // Defer database requests until after the auth callback has returned.
        Promise.resolve()
          .then(() => loadUserContext(session.user))
          .catch(error => {
            console.error('Unable to load authenticated user context:', error);
            window.supabaseState.isLoading = false;
            window.supabaseState.error = error.message;
            publishAuthState();
          });
      } else if (event === 'SIGNED_OUT' || event === 'INITIAL_SESSION') {
        clearAuthState();
      }
    });
  } catch (error) {
    console.error('Supabase auth initialization failed:', error);
    window.supabaseState.isLoading = false;
    window.supabaseState.error = error.message;
    publishAuthState();
  }
}

async function signIn(email, password) {
  const data = await authService.signIn(email, password);
  if (data.user) await loadUserContext(data.user);
  return data;
}

async function signUp(email, password, metadata = {}) {
  const data = await authService.signUp(email, password, metadata);
  if (data.session?.user) await loadUserContext(data.session.user);
  return data;
}

async function signOut() {
  await authService.signOut();
  clearAuthState();
}

function hasRole(role) {
  return window.supabaseState.roles.includes(role);
}

function isAdmin() {
  return hasRole('admin');
}

function isTourGuide() {
  return hasRole('tour_guide');
}

function isLocalTourist() {
  return hasRole('local_tourist');
}

function isInternationalTourist() {
  return hasRole('international_tourist');
}

function getPrimaryRole() {
  const priority = ['admin', 'tour_guide', 'local_tourist', 'international_tourist'];
  return priority.find(role => hasRole(role)) || null;
}

async function updateProfile(updates) {
  const user = window.supabaseState.user;
  if (!user) throw new Error('You must be signed in to update your profile.');

  const profile = await profileService.updateProfile(user.id, updates);
  window.supabaseState.profile = profile;
  publishAuthState();
  return profile;
}

window.supabaseAuth = {
  signIn,
  signUp,
  signOut,
  hasRole,
  isAdmin,
  isTourGuide,
  isLocalTourist,
  isInternationalTourist,
  getPrimaryRole,
  updateProfile,
  onAuthStateChange: authService.onAuthStateChange,
  get state() { return window.supabaseState; }
};

window.supabase = supabase;

if (document.readyState === 'loading') {
  document.addEventListener('DOMContentLoaded', initSupabaseAuth, { once: true });
} else {
  initSupabaseAuth();
}
