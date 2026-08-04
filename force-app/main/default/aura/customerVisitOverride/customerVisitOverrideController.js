({
    doInit: function (component) {
        var directRecordId = component.get('v.recordId');
        if (directRecordId) {
            component.set('v.resolvedRecordId', directRecordId);
            component.set('v.isReady', true);
            return;
        }

        var pageRef = component.get('v.pageReference') || {};
        var state = pageRef.state || {};
        var resolved = state.recordId || state.c__recordId;

        if (!resolved && state.inContextOfRef) {
            try {
                var encoded = state.inContextOfRef;
                if (encoded.indexOf('1.') === 0) {
                    encoded = encoded.substring(2);
                }
                var decoded = JSON.parse(atob(encoded));
                resolved = decoded && decoded.attributes ? decoded.attributes.recordId : null;
            } catch (e) {
                resolved = null;
            }
        }

        component.set('v.resolvedRecordId', resolved || null);
        component.set('v.isReady', true);
    }
});