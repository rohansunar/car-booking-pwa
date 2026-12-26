const fs = require('fs');
const path = require('path');

const schemaDir = path.join(__dirname, '../schemas');
const migrationDir = path.join(
  __dirname,
  '../migrations'
);

const tableDir = path.join(schemaDir, 'tables');
// Root schema files have dependencies: types are used by tables, and route
// search functions depend on the tables and stop-pair view. Keep this order
// explicit instead of relying on alphabetical filenames.
const rootFiles = [
  'types.sql',
  'user_helpers.sql',
  'get_locations.sql',
  'search_route_stop_pairs.sql',
  'search_route_available_seats.sql',
  'search_available_routes.sql',
  'release_expired_bookings.sql',
  'vehicle_subscriptions.sql',
  'customers.sql',
  'trip_stop_points.sql',
  'email_notifications.sql',
].filter(file => fs.existsSync(path.join(schemaDir, file)));
const tableFiles = fs.readdirSync(tableDir)
  .filter(file => file.endsWith('.sql'))
  .sort()
  .map(file => path.join('tables', file));
const supportFiles = fs.readdirSync(schemaDir)
  .filter(file => file.endsWith('.sql') && file === '999_support.sql')
  .sort();
const typeFiles = rootFiles.filter(file => file === 'types.sql');
const routeFiles = rootFiles.filter(file => file !== 'types.sql');
const files = [...typeFiles, ...tableFiles, ...routeFiles, ...supportFiles];

const sql = files.map(file => {
  const content = fs.readFileSync(
    path.join(schemaDir, file),
    'utf8'
  );

  return `\n-- ${file}\n${content}`;
}).join('\n');

const timestamp = new Date()
  .toISOString()
  .replace(/[-:T.Z]/g, '')
  .slice(0, 14);

const migrationFile = path.join(
  migrationDir,
  `${timestamp}_initial_schema.sql`
);

fs.writeFileSync(migrationFile, sql);

console.log(`Migration created: ${migrationFile}`);
