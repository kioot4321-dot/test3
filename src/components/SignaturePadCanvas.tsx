import React, { useEffect, useRef } from 'react';
import { PenLine } from 'lucide-react';

interface SignaturePadCanvasProps {
  hasStroke: boolean;
  onHasStrokeChange: (hasStroke: boolean) => void;
  clearTrigger: number;
  exportRef: React.MutableRefObject<(() => string) | null>;
}

export const SignaturePadCanvas: React.FC<SignaturePadCanvasProps> = ({
  hasStroke,
  onHasStrokeChange,
  clearTrigger,
  exportRef,
}) => {
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const drawingRef = useRef(false);
  const lastPosRef = useRef<{ x: number; y: number }>({ x: 0, y: 0 });
  const hasStrokeRef = useRef(hasStroke);

  hasStrokeRef.current = hasStroke;

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const rect = canvas.getBoundingClientRect();
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const w = Math.max(240, Math.round(rect.width || 300));
    const h = 156;
    canvas.width = Math.round(w * dpr);
    canvas.height = Math.round(h * dpr);
    const ctx = canvas.getContext('2d');
    if (ctx) {
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      ctx.lineWidth = 3;
      ctx.strokeStyle = '#0f172a';
    }
  }, []);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    if (ctx) {
      ctx.save();
      ctx.setTransform(1, 0, 0, 1, 0, 0);
      ctx.clearRect(0, 0, canvas.width, canvas.height);
      ctx.restore();
    }
    onHasStrokeChange(false);
  }, [clearTrigger, onHasStrokeChange]);

  useEffect(() => {
    exportRef.current = () => {
      if (!hasStrokeRef.current) return '';
      const src = canvasRef.current;
      if (!src) return '';
      const out = document.createElement('canvas');
      out.width = 560;
      out.height = 220;
      const ctx = out.getContext('2d');
      if (!ctx) return '';
      ctx.drawImage(src, 0, 0, 560, 220);
      return out.toDataURL('image/png');
    };
  }, [exportRef]);

  const getPoint = (e: React.PointerEvent<HTMLCanvasElement>) => {
    const canvas = canvasRef.current!;
    const rect = canvas.getBoundingClientRect();
    return {
      x: Math.max(0, Math.min(rect.width, e.clientX - rect.left)),
      y: Math.max(0, Math.min(rect.height, e.clientY - rect.top)),
    };
  };

  const handlePointerDown = (e: React.PointerEvent<HTMLCanvasElement>) => {
    e.preventDefault();
    e.currentTarget.setPointerCapture(e.pointerId);
    drawingRef.current = true;
    const pt = getPoint(e);
    lastPosRef.current = pt;
    const ctx = canvasRef.current?.getContext('2d');
    if (ctx) {
      ctx.beginPath();
      ctx.arc(pt.x, pt.y, 1.5, 0, Math.PI * 2);
      ctx.fillStyle = '#0f172a';
      ctx.fill();
    }
    if (!hasStrokeRef.current) {
      onHasStrokeChange(true);
    }
  };

  const handlePointerMove = (e: React.PointerEvent<HTMLCanvasElement>) => {
    if (!drawingRef.current) return;
    e.preventDefault();
    const pt = getPoint(e);
    const ctx = canvasRef.current?.getContext('2d');
    if (ctx) {
      ctx.beginPath();
      ctx.moveTo(lastPosRef.current.x, lastPosRef.current.y);
      ctx.lineTo(pt.x, pt.y);
      ctx.stroke();
    }
    lastPosRef.current = pt;
  };

  const handlePointerUp = () => {
    drawingRef.current = false;
  };

  return (
    <div className="relative overflow-hidden rounded-2xl border-2 border-slate-300 bg-white">
      <canvas
        ref={canvasRef}
        onPointerDown={handlePointerDown}
        onPointerMove={handlePointerMove}
        onPointerUp={handlePointerUp}
        onPointerCancel={handlePointerUp}
        className="block h-[156px] w-full touch-none cursor-crosshair select-none"
      />
      {!hasStroke && (
        <div className="pointer-events-none absolute inset-0 flex flex-col items-center justify-center text-slate-400">
          <PenLine className="mb-1 h-5 w-5 opacity-50" />
          <span className="text-xs font-semibold opacity-75">
            이곳에 손가락 또는 마우스로 서명하세요
          </span>
        </div>
      )}
    </div>
  );
};
