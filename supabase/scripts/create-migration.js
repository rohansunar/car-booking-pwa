const fs = require('fs');
const path = require('path');

const schemaDir = path.join(__dirname, '../schemas');
const migrationDir = path.join(
  __dirname,
  '../migrations'
);

const files = fs.readdirSync(schemaDir)
  .filter(file => file.endsWith('.sql'))
  .sort();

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