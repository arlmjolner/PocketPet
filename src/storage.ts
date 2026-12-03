import type { SQLiteDatabase } from 'expo-sqlite';

export function initialize(db: SQLiteDatabase) {
  return db.execAsync(`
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
  `);
}

export type Task = { id: number; body: string; done: number };
export type Goal = { id: number; title: string; done: number };
