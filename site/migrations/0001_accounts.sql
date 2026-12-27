-- The first four tables are better-auth's, which reads and writes them by these names.
create table user (
  id text not null primary key,
  name text not null,
  email text not null unique,
  emailVerified integer not null,
  image text,
  createdAt date not null,
  updatedAt date not null,
  -- The site keeps no address. better-auth needs one, so it holds the player's Discord id: 42@discord.invalid.
  discordId text not null generated always as (substr(email, 1, instr(email, '@') - 1)) virtual,
  usedAt text not null default (strftime('%Y-%m-%dT%H:%M:%fZ'))
);

create table session (
  id text not null primary key,
  expiresAt date not null,
  token text not null unique,
  createdAt date not null,
  updatedAt date not null,
  ipAddress text,
  userAgent text,
  userId text not null references user (id) on delete cascade
);
create index session_userId on session (userId);

create table account (
  id text not null primary key,
  accountId text not null,
  providerId text not null,
  userId text not null references user (id) on delete cascade,
  accessToken text,
  refreshToken text,
  idToken text,
  accessTokenExpiresAt date,
  refreshTokenExpiresAt date,
  scope text,
  password text,
  createdAt date not null,
  updatedAt date not null
);
create index account_userId on account (userId);

-- Stays empty: better-auth does not start without it, and keeps a sign in under way in a cookie.
create table verification (
  id text not null primary key,
  identifier text not null,
  value text not null,
  expiresAt date not null,
  createdAt date not null,
  updatedAt date not null
);

-- A key RuneUI shares with, one for each computer. Its secret is kept only as a hash.
create table key (
  id text not null primary key,
  userId text not null references user (id) on delete cascade,
  secretHash text not null,
  madeAt text not null default (strftime('%Y-%m-%dT%H:%M:%fZ'))
);
create index key_userId on key (userId);

-- A shared profile. `public` is the player's choice and `review` the admin's, and `listing` is what the two come to.
create table profile (
  code text not null primary key,
  userId text not null references user (id) on delete cascade,
  name text not null,
  purpose text not null,
  layout text not null,
  text text not null,
  public integer not null,
  review text not null default 'waiting' check (review in ('waiting', 'public', 'off')),
  listing text not null generated always as (iif(public, review, 'private')) virtual,
  imports integer not null default 0,
  madeAt text not null default (strftime('%Y-%m-%dT%H:%M:%fZ')),
  updatedAt text not null default (strftime('%Y-%m-%dT%H:%M:%fZ'))
);
create index profile_userId on profile (userId);
create index profile_listing on profile (listing, imports);

-- Players who may not make keys, also after they delete their account.
create table blocked (
  discordId text not null primary key,
  madeAt text not null default (strftime('%Y-%m-%dT%H:%M:%fZ'))
);
