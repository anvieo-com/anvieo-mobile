import 'package:shared_preferences/shared_preferences.dart';
import '../api/api_models.dart';

class TenantStorage {
  TenantStorage._();

  static const String _keyTenantId = 'tenant_id';
  static const String _keyTenantName = 'tenant_name';
  static const String _keyTenantLegalName = 'tenant_legal_name';
  static const String _keyTenantLogo = 'tenant_logo';
  static const String _keyTenantLogoUrl = 'tenant_logo_url';
  static const String _keyTenantAddress = 'tenant_address';
  static const String _keyTenantPhone = 'tenant_phone';
  static const String _keyTenantEmail = 'tenant_email';
  static const String _keyTenantWebsite = 'tenant_website';

  /// Save essential tenant info to SharedPreferences
  static Future<void> saveTenantInfo(TenantInfo tenant) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyTenantId, tenant.id);
    await prefs.setString(_keyTenantName, tenant.name);

    if (tenant.legalName != null && tenant.legalName!.isNotEmpty) {
      await prefs.setString(_keyTenantLegalName, tenant.legalName!);
    }
    if (tenant.logo != null && tenant.logo!.isNotEmpty) {
      await prefs.setString(_keyTenantLogo, tenant.logo!);
    }
    if (tenant.logoUrl != null && tenant.logoUrl!.isNotEmpty) {
      await prefs.setString(_keyTenantLogoUrl, tenant.logoUrl!);
    }
    if (tenant.address != null && tenant.address!.isNotEmpty) {
      await prefs.setString(_keyTenantAddress, tenant.address!);
    }
    if (tenant.phone != null && tenant.phone!.isNotEmpty) {
      await prefs.setString(_keyTenantPhone, tenant.phone!);
    }
    if (tenant.email != null && tenant.email!.isNotEmpty) {
      await prefs.setString(_keyTenantEmail, tenant.email!);
    }
    if (tenant.website != null && tenant.website!.isNotEmpty) {
      await prefs.setString(_keyTenantWebsite, tenant.website!);
    }
  }

  /// Get base64 logo string of tenant if available
  static Future<String?> getTenantLogo() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyTenantLogo);
  }

  /// Get tenant name if available
  static Future<String?> getTenantName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyTenantName);
  }

  /// Get all essential tenant info
  static Future<Map<String, String?>> getTenantInfo() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'id': prefs.getString(_keyTenantId),
      'name': prefs.getString(_keyTenantName),
      'legal_name': prefs.getString(_keyTenantLegalName),
      'logo': prefs.getString(_keyTenantLogo),
      'logo_url': prefs.getString(_keyTenantLogoUrl),
      'address': prefs.getString(_keyTenantAddress),
      'phone': prefs.getString(_keyTenantPhone),
      'email': prefs.getString(_keyTenantEmail),
      'website': prefs.getString(_keyTenantWebsite),
    };
  }

  /// Check if tenant info exists in local storage
  static Future<bool> hasTenantInfo() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_keyTenantName);
    return name != null && name.isNotEmpty;
  }

  /// Clear tenant info
  static Future<void> clearTenantInfo() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyTenantId);
    await prefs.remove(_keyTenantName);
    await prefs.remove(_keyTenantLegalName);
    await prefs.remove(_keyTenantLogo);
    await prefs.remove(_keyTenantLogoUrl);
    await prefs.remove(_keyTenantAddress);
    await prefs.remove(_keyTenantPhone);
    await prefs.remove(_keyTenantEmail);
    await prefs.remove(_keyTenantWebsite);
  }
}
