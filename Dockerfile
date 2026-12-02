FROM python:3.10-bookworm
LABEL numigi <contact@numigi.com>

# Generate locale C.UTF-8 for postgres and general locale data
ENV LANG C.UTF-8

# Set the version of Odoo
ENV ODOO_VERSION 18.0


RUN apt-get update && \
    apt-get install -y --no-install-recommends \
    build-essential \
    ca-certificates \
    curl \
    dirmngr \
    fonts-noto-cjk \
    gcc \
    git-core \
    gnupg \
    libldap2-dev \
    liblz-dev \
    libev-dev \
    libpq-dev \
    libsasl2-dev \
    libssl-dev \
    libxml2-dev \
    libxslt1-dev \
    node-less \
    npm \
    python3-dev \
    python3-pip \
    xz-utils \
    && curl -o wkhtmltox.deb -sSL https://github.com/wkhtmltopdf/packaging/releases/download/0.12.6.1-3/wkhtmltox_0.12.6.1-3.bookworm_amd64.deb \
    && apt-get install -y --no-install-recommends ./wkhtmltox.deb \
    && rm -rf /var/lib/apt/lists/* wkhtmltox.deb

RUN echo "deb http://apt.postgresql.org/pub/repos/apt $(lsb_release -cs)-pgdg main" > /etc/apt/sources.list.d/pgdg.list \
    && GNUPGHOME="$(mktemp -d)" \
    && export GNUPGHOME \
    && repokey='B97B0AFCAA1A47F044F244A07FCC7D46ACCC4CF8' \
    && gpg --batch --keyserver keyserver.ubuntu.com --recv-keys "${repokey}" \
    && gpg --batch --armor --export "${repokey}" > /etc/apt/trusted.gpg.d/pgdg.gpg.asc \
    && gpgconf --kill all \
    && rm -rf "$GNUPGHOME" \
    && apt-get update  \
    && apt-get install --no-install-recommends -y postgresql-client \
    && rm -f /etc/apt/sources.list.d/pgdg.list \
    && rm -rf /var/lib/apt/lists/*

RUN npm install -g rtlcss

RUN psql --version && \
    git config --global user.name "Odoo" && \
    git config --global user.email "root@localhost"

COPY docker_files/odoo-requirements.txt docker_files/extra-requirements.txt /
# setuptools >= 82 no longer ships pkg_resources, which the setup.py of some
# pinned sdists still imports (e.g. cbor2==5.4.2). Constrain setuptools both for
# the install and for the isolated build environments:
# PIP_CONSTRAINT for pip < 25.3, PIP_BUILD_CONSTRAINT for pip >= 25.3.
RUN echo "setuptools<82" > /tmp/build-constraints.txt && \
    PIP_CONSTRAINT=/tmp/build-constraints.txt \
    PIP_BUILD_CONSTRAINT=/tmp/build-constraints.txt \
    pip3 install -r /odoo-requirements.txt -r extra-requirements.txt && \
    rm /odoo-requirements.txt /extra-requirements.txt /tmp/build-constraints.txt

# Files to run the tests
# run_pytest to run the test with pytest-odoo
COPY ./docker_files/run_pytest.sh /usr/local/bin/
RUN chmod +x /usr/local/bin/run_pytest.sh

# Configuration of the coverage report
COPY ./.coveragerc .

ENV ODOO_HOME /home/odoo
RUN useradd -d "${ODOO_HOME}" -m -s /bin/bash odoo

# Set the default config file
ENV ODOO_RC /etc/odoo/odoo.conf
COPY --chown=odoo docker_files/odoo.conf /etc/odoo/

# required for pytest-odoo
ENV OPENERP_SERVER "${ODOO_RC}"

ENV ODOO_DATA /var/lib/odoo
ENV EXTRA_ADDONS /mnt/extra-addons
RUN mkdir -p "${ODOO_DATA}" "${EXTRA_ADDONS}" /var/log/odoo \
    && chown -R odoo:odoo "${ODOO_DATA}" "${EXTRA_ADDONS}" /var/log/odoo
VOLUME ["${ODOO_DATA}", "${EXTRA_ADDONS}"]

COPY docker_files/entrypoint.sh /
RUN chmod +x /entrypoint.sh
ENTRYPOINT ["/entrypoint.sh"]

CMD ["odoo"]

EXPOSE 8069 8071 8072

ENV ODOO_DIR /usr/local/lib/python3.10/site-packages
COPY .odoo-source-code ${ODOO_DIR}
COPY .extra-addons ${ODOO_DIR}/odoo/addons

COPY --chown=odoo /docker_files/odoo-bin /bin/odoo
RUN chmod +x /bin/odoo

USER odoo