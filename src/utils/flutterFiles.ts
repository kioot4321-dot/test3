import JSZip from 'jszip';

export interface FlutterProjectFile {
  path: string;
  label: string;
  category: 'workflow' | 'android' | 'config' | 'core' | 'screens' | 'widgets';
  language: 'dart' | 'xml' | 'yaml' | 'markdown';
  content: string;
}

const rawFlutterModules = import.meta.glob('/flutter_patrol_app/**/*', {
  query: '?raw',
  import: 'default',
  eager: true,
}) as Record<string, string>;

const rawWorkflowModules = import.meta.glob('/.github/workflows/build-apk.yml', {
  query: '?raw',
  import: 'default',
  eager: true,
}) as Record<string, string>;

function detectLanguage(path: string): FlutterProjectFile['language'] {
  if (path.endsWith('.dart')) return 'dart';
  if (path.endsWith('.xml')) return 'xml';
  if (path.endsWith('.yml') || path.endsWith('.yaml')) return 'yaml';
  return 'markdown';
}

function detectCategory(path: string): FlutterProjectFile['category'] {
  if (path.includes('.github/workflows')) return 'workflow';
  if (path.includes('android/')) return 'android';
  if (path.includes('lib/screens/')) return 'screens';
  if (path.includes('lib/widgets/')) return 'widgets';
  if (path.includes('lib/')) return 'core';
  return 'config';
}

export function getFlutterProjectFiles(): FlutterProjectFile[] {
  const files: FlutterProjectFile[] = [];

  for (const [fullPath, content] of Object.entries(rawWorkflowModules)) {
    const cleanPath = fullPath.replace(/^\//, '');
    files.push({
      path: cleanPath,
      label: cleanPath,
      category: 'workflow',
      language: 'yaml',
      content,
    });
  }

  for (const [fullPath, content] of Object.entries(rawFlutterModules)) {
    const cleanPath = fullPath.replace(/^\/flutter_patrol_app\//, '');
    files.push({
      path: cleanPath,
      label: cleanPath,
      category: detectCategory(cleanPath),
      language: detectLanguage(cleanPath),
      content,
    });
  }

  const order: Record<FlutterProjectFile['category'], number> = {
    workflow: 0,
    android: 1,
    config: 2,
    core: 3,
    screens: 4,
    widgets: 5,
  };

  return files.sort((a, b) => {
    const diff = order[a.category] - order[b.category];
    return diff !== 0 ? diff : a.path.localeCompare(b.path);
  });
}

export async function downloadFlutterProjectZip(): Promise<void> {
  const zip = new JSZip();
  const files = getFlutterProjectFiles();

  for (const file of files) {
    zip.file(file.path, file.content);
  }

  const blob = await zip.generateAsync({ type: 'blob' });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = 'sangri-patrol-flutter-android.zip';
  document.body.appendChild(a);
  a.click();
  document.body.removeChild(a);
  URL.revokeObjectURL(url);
}
