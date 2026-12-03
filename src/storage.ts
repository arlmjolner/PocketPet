import type { SQLiteDatabase } from 'expo-sqlite';

export function initialize(db: SQLiteDatabase) {
  return db.execAsync(`
    PRAGMA foreign_keys = ON;
    CREATE TABLE IF NOT EXISTS tasks (
      id INTEGER PRIMARY KEY,
      body TEXT NOT NULL,
      done INTEGER NOT NULL DEFAULT 0
    );
    CREATE TABLE IF NOT EXISTS goals (
      id INTEGER PRIMARY KEY,
      title TEXT NOT NULL,
      done INTEGER NOT NULL DEFAULT 0
    );
    CREATE TABLE IF NOT EXISTS meeting_tasks (
      meeting_key TEXT PRIMARY KEY NOT NULL,
      task_id INTEGER NOT NULL REFERENCES tasks(id)
    );
    CREATE TABLE IF NOT EXISTS goal_tasks (
      task_id INTEGER PRIMARY KEY,
      goal_id INTEGER NOT NULL,
      FOREIGN KEY (task_id) REFERENCES tasks(id),
      FOREIGN KEY (goal_id) REFERENCES goals(id)
    );
  `);
}

export type Task = { id: number; body: string; done: number; goal_id: number | null };
export type Goal = { id: number; title: string; done: number };

export async function insertTask(db: SQLiteDatabase, body: string, goalId: number | null) {
  if (goalId === null) {
    await db.runAsync('INSERT INTO tasks(body) VALUES (?)', body);
    return;
  }
  await db.withExclusiveTransactionAsync(async transaction => {
    const goal = await transaction.getFirstAsync('SELECT id FROM goals WHERE id = ?', goalId);
    if (!goal) throw new Error('The selected goal could not be found.');
    const task = await transaction.runAsync('INSERT INTO tasks(body) VALUES (?)', body);
    await transaction.runAsync('INSERT INTO goal_tasks(task_id, goal_id) VALUES (?, ?)', task.lastInsertRowId, goalId);
  });
}
