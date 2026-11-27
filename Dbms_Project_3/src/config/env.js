const path = require('path');
const dotenv = require('dotenv');

dotenv.config({ path: path.resolve(process.cwd(), '.env') });

const config = {
  nodeEnv: process.env.NODE_ENV || 'development',
  port: Number(process.env.PORT || 3000),
  host: process.env.HOST || '0.0.0.0',
  mysql: {
    host: process.env.MYSQL_HOST || '127.0.0.1',
    port: Number(process.env.MYSQL_PORT || 3306),
    database: process.env.MYSQL_DATABASE || 'smart_workspace_db',
    adminUser: process.env.MYSQL_ADMIN_USER || 'root',
    adminPassword: process.env.MYSQL_ADMIN_PASSWORD || '',
    appUser: process.env.MYSQL_APP_USER || 'app_workspace_svc',
    appPassword: process.env.MYSQL_APP_PASSWORD || 'AppWorkspace#2026!',
    roles: {
      employee: {
        user: process.env.MYSQL_ROLE_EMPLOYEE_USER || 'demo_employee',
        password: process.env.MYSQL_ROLE_EMPLOYEE_PASSWORD || 'EmpUser#2026!'
      },
      facility: {
        user: process.env.MYSQL_ROLE_FACILITY_USER || 'demo_facility',
        password: process.env.MYSQL_ROLE_FACILITY_PASSWORD || 'FacUser#2026!'
      },
      security: {
        user: process.env.MYSQL_ROLE_SECURITY_USER || 'demo_security',
        password: process.env.MYSQL_ROLE_SECURITY_PASSWORD || 'SecUser#2026!'
      },
      admin: {
        user: process.env.MYSQL_ROLE_ADMIN_USER || 'demo_admin',
        password: process.env.MYSQL_ROLE_ADMIN_PASSWORD || 'AdmUser#2026!'
      }
    }
  },
  mongo: {
    uri: process.env.MONGO_URI || 'mongodb://127.0.0.1:27017',
    database: process.env.MONGO_DATABASE || 'smart_workspace_nosql'
  }
};

module.exports = config;
