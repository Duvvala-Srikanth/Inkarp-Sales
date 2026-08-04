export function buildStatusChangeDetail({ recordId, previousStatus, currentStatus, requiredFields }) {
    const normalizedRequiredFields = Array.isArray(requiredFields)
        ? requiredFields.map((fieldConfig) => ({
              apiName: fieldConfig.apiName,
              label: fieldConfig.label
          }))
        : [];

    return {
        recordId,
        previousStatus,
        currentStatus,
        requiredFields: normalizedRequiredFields,
        requiredFieldApiNames: normalizedRequiredFields.map((fieldConfig) => fieldConfig.apiName),
        requiredFieldLabels: normalizedRequiredFields.map((fieldConfig) => fieldConfig.label)
    };
}