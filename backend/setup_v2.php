<?php
// Run only with PHP CLI. Existing tables and accounts are never deleted.
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }
require __DIR__ . '/config.php';
function initialPassword(string $role): string {
 $name = 'PKLIFY_' . strtoupper($role) . '_PASSWORD';
 $value = getenv($name);
 if ($value === false || strlen($value) < 8) {
  fwrite(STDERR, "Atur $name minimal 8 karakter sebelum menjalankan setup.\n");
  exit(1);
 }
 return $value;
}
$pdo->exec(file_get_contents(__DIR__ . '/schema_v2.sql'));
require __DIR__ . '/location_workflow_migration.php';
ensureLocationWorkflowColumns($pdo);
$accounts = [
 ['Admin PKLify','admin','admin',initialPassword('admin')],
 ['Guru Percobaan','guru','198701012026101301',initialPassword('guru')],
 ['Siswa Percobaan','siswa','2026101301',initialPassword('siswa')],
];
foreach ($accounts as $a) {
 $q=$pdo->prepare('INSERT IGNORE INTO p2_users(nama,role,identity,password) VALUES(?,?,?,?)');
 $q->execute([$a[0],$a[1],$a[2],password_hash($a[3],PASSWORD_DEFAULT)]);
}
$guru=$pdo->query("SELECT id FROM p2_users WHERE identity='198701012026101301'")->fetchColumn();
$siswa=$pdo->query("SELECT id FROM p2_users WHERE identity='2026101301'")->fetchColumn();
$q=$pdo->prepare('INSERT IGNORE INTO p2_placements(siswa_id,guru_id,tempat,start_date,end_date,holidays) VALUES(?,?,?,?,?,?)');
$q->execute([$siswa,$guru,'Belum ditentukan',date('Y-m-d'),date('Y-m-d',strtotime('+90 days')),'']);
echo "Setup selesai. Akun lama dan aktivitas lama dipertahankan.\n";
