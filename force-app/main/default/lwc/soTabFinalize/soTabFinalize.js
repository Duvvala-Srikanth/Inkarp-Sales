import { LightningElement, api, track } from 'lwc';

export default class SoTabFinalize extends LightningElement {
    @api fieldConfig     = [];
    @api soRecord;
    @api isLocked        = false;
    @api isReadOnly      = false;
    @api approvalState;
    @api gateConditions  = []; // passed from orchestrator

    @track showConfirmModal = false;

    // ── Completion state ──────────────────────────────────────────────────────

    get isCompleted() {
        return this.soRecord && this.soRecord.Status === 'Completed';
    }

    get completionDate() {
        if (!this.soRecord || !this.soRecord.LastModifiedDate) return '—';
        try {
            return new Date(this.soRecord.LastModifiedDate).toLocaleDateString('en-IN', {
                year: 'numeric', month: 'short', day: '2-digit'
            });
        } catch (e) { return '—'; }
    }

    // ── Gate conditions (decorated with icon + colour) ────────────────────────

    get decoratedConditions() {
        return (Array.isArray(this.gateConditions) ? this.gateConditions : []).map(c => ({
            ...c,
            icon:      c.met ? 'utility:success' : 'utility:error',
            iconStyle: c.met
                ? '--sds-c-icon-color-foreground-default:#027948;'
                : '--sds-c-icon-color-foreground-default:#c23934;'
        }));
    }

    // ── Progress ──────────────────────────────────────────────────────────────

    get metCount() {
        return (this.decoratedConditions).filter(c => c.met).length;
    }

    get totalCount() {
        return this.decoratedConditions.length;
    }

    get allGatesMet() {
        return this.totalCount > 0 && this.metCount === this.totalCount;
    }

    get progressLabel() {
        return this.allGatesMet ? 'All conditions met — ready to complete' : 'Complete all conditions to unlock';
    }

    get progressBarStyle() {
        const pct = this.totalCount ? Math.round((this.metCount / this.totalCount) * 100) : 0;
        const color = this.allGatesMet ? '#027948' : '#0176d3';
        return `background:${color};border-radius:4px;height:8px;width:${pct}%;transition:width 0.3s ease;`;
    }

    // ── Actions ───────────────────────────────────────────────────────────────

    handleMarkComplete() {
        this.showConfirmModal = true;
    }

    handleCancelComplete() {
        this.showConfirmModal = false;
    }

    handleConfirmComplete() {
        this.showConfirmModal = false;
        this.dispatchEvent(new CustomEvent('tabsave', {
            detail: { fieldMap: { Status: 'Completed' } },
            bubbles: true, composed: true
        }));
    }
}