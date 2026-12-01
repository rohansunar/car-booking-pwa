const fs = require('fs');
const path = require('path');

const schemaDir = path.join(__dirname, '../schemas');
const migrationDir = path.join(
  __dirname,
  '../migrations'
);

const tableDir = path.join(schemaDir, 'tables');
const rootFiles = fs.readdirSync(schemaDir)
  .filter(file => file.endsWith('.sql') && file !== '999_support.sql')
  .sort();
const tableFiles = fs.readdirSync(tableDir)
  .filter(file => file.endsWith('.sql'))
  .sort()
  .map(file => path.join('tables', file));
const supportFiles = fs.readdirSync(schemaDir)
  .filter(file => file.endsWith('.sql') && file === '999_support.sql')
  .sort();
const files = [...rootFiles, ...tableFiles, ...supportFiles];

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