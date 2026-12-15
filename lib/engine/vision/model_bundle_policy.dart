/// Experimental bundles keep their real provenance; they never masquerade as confirmed labels.
class ModelBundlePolicy {
  const ModelBundlePolicy._();

  static const String experimentalReference = 'experimental_v3_weak_labels';
  static const String unconfirmedV3 = 'unconfirmed_v3';
  static const String confirmedOnly = 'confirmed_only';
  static const String availableLabels001 = 'available_labels_001';
  static const String autoIqaReference =
      'automatic_rules_and_synthetic_interventions_not_human_confirmed';
  static const String proxyColorDifference = 'proxy_color_difference';
  static const String litertMobileSam = 'iqa-tongue-coating-litert';
  static const String tongueSurfaceV3 = 'roboflow_tongue_surface_v3';

  static bool accepts(String mode, String stage, String reference) {
    if (mode == litertMobileSam || mode == 'litert') {
      return true;
    }
    if (mode == 'confirmed') {
      return (stage == 'detection' ||
              stage == 'quality' ||
              stage == 'segmentation') &&
          reference == confirmedOnly;
    }
    if (mode == 'experimental' ||
        mode == 'available_labels_001' ||
        mode == tongueSurfaceV3) {
      if (stage == 'detection') {
        return reference == experimentalReference ||
            reference == availableLabels001 ||
            reference == tongueSurfaceV3;
      }
      if (stage == 'quality') {
        return reference == experimentalReference ||
            reference == autoIqaReference;
      }
      if (stage == 'segmentation') {
        return reference == unconfirmedV3 ||
            reference == proxyColorDifference ||
            reference == availableLabels001;
      }
    }
    return false;
  }
}
