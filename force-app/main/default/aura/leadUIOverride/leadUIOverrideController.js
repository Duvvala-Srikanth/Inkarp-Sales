({
    doInit: function (component) {
        console.info('[leadActionOverride] init start');
        var directRecordId = component.get('v.recordId');
        if (directRecordId) {
            console.info('[leadActionOverride] recordId from force:hasRecordId', directRecordId);
            component.set('v.resolvedRecordId', directRecordId);
            component.set('v.isReady', true);
            return;
        }

        var pageRef = component.get('v.pageReference') || {};
        var state = pageRef.state || {};
        console.info('[leadActionOverride] pageReference state', JSON.stringify(state));
        var resolved = state.recordId || state.c__recordId;

        if (!resolved && state.inContextOfRef) {
            try {
                var encoded = state.inContextOfRef;
                if (encoded.indexOf('1.') === 0) {
                    encoded = encoded.substring(2);
                }
                var decoded = JSON.parse(atob(encoded));
                resolved = decoded && decoded.attributes ? decoded.attributes.recordId : null;
                console.info('[leadActionOverride] recordId from inContextOfRef', resolved);
            } catch (e) {
                console.error('[leadActionOverride] failed to decode inContextOfRef', e);
                resolved = null;
            }
        }
        component.set('v.resolvedRecordId', resolved || null);
        console.info('[leadActionOverride] resolvedRecordId set', component.get('v.resolvedRecordId'));
        component.set('v.isReady', true);
    }
});